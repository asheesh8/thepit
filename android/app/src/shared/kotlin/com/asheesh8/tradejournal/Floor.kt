package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.data.floor.FloorChat
import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorMe
import com.asheesh8.tradejournal.data.floor.FloorMessage
import com.asheesh8.tradejournal.data.floor.FloorPerson
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.floor.FloorThread
import com.asheesh8.tradejournal.data.floor.Reported
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Stop
import com.asheesh8.tradejournal.rules.json
import com.asheesh8.tradejournal.rules.mine
import java.io.File
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

sealed interface FloorPage {
    data class Item(val ref: FloorItem.Ref) : FloorPage

    data class CallOut(val trade: String, val name: String) : FloorPage

    data class Person(val id: String) : FloorPage

    data object People : FloorPage

    /** Changing what others see of this trader. */
    data object Edit : FloorPage

    /** What this trader shared, the way it stands in the feed. */
    data object MyPosts : FloorPage

    data class Chat(val id: String) : FloorPage

    /** What a group wrote down together. */
    data class SharedNotes(val chat: String) : FloorPage

    data object NewChat : FloorPage

    data object Write : FloorPage

    data class Share(val trade: String) : FloorPage

    data class Report(val what: Reported) : FloorPage

    data class Request(val id: String) : FloorPage

    data object AskForFeature : FloorPage

    /** Why somebody trades, and what shaped how. */
    data class ResourceLinks(val person: String, val name: String) : FloorPage

    data object AddResourceLink : FloorPage
}

/** What the Floor shows, and where on it the trader is. [kept] remembers which chats were read. */
class Floor(val service: FloorService?, private val kept: File) {
    enum class Scope {
        Everyone,
        Following,
    }

    val communityNeeds = CommunityNeeds(service?.communityNeeds)
    val profileDetails = ProfileDetailsStore(service?.profileDetails)
    val notices = NoticeBook(service?.notices, File(kept.parentFile, "notices.json"))

    /**
     * One page on top of the feed. [lifted] is what was tapped and [from] where on the screen it was, so the page can
     * start from there.
     */
    class Stop(
        val page: FloorPage,
        val lifted: Any? = null,
        val from: Float? = null,
        /** Where the panel began on the page before. */
        val panel: Float? = null,
    ) {
        val id = count++
        /** On its way out. */
        var leaving by mutableStateOf(false)
        /** It has come in, so turning the phone doesn't bring it in again. */
        var here = false
        /** What is being written on it: a picture to go with the words. */
        var picture by mutableStateOf<ByteArray?>(null)

        private companion object {
            var count = 0
        }
    }

    /** Called with someone this trader just blocked. */
    var blocked: (person: String) -> Unit = {}

    val path = mutableStateListOf<Stop>()
    var scope by mutableStateOf(Scope.Everyone)
    var me by mutableStateOf<FloorMe?>(null)
        private set

    /** Every trade and post seen so far, so giving props in one place shows everywhere. */
    val items = mutableStateMapOf<FloorItem.Ref, FloorItem>()
    val lists = mutableStateMapOf<Scope, List<FloorItem.Ref>>()
    private val finished = mutableSetOf<Scope>()
    private val loading = mutableSetOf<Scope>()
    var chats by mutableStateOf<List<FloorChat>?>(null)
        private set

    private val seen = mutableStateMapOf<String, Long>()
    /** Something the trader tried that didn't work, in words. */
    var problem by mutableStateOf<String?>(null)
    /** The Floor couldn't be reached when it was opened. */
    var away by mutableStateOf(false)
        private set

    /** Goes up when something of this trader's own comes into the feed, which then goes to its top to show it. */
    var arrived by mutableStateOf(0)
        private set

    var shown = 0
    /** Where the panel starts on the page now showing. Not drawn from, only handed to the next page. */
    var panel = 0f

    init {
        try {
            if (kept.exists()) seen.putAll(json.decodeFromString(reading, kept.readText()))
        } catch (_: IllegalArgumentException) {} catch (_: IOException) {}
    }

    /** Everything on this phone is being erased. */
    fun erase() {
        seen.clear()
        kept.delete()
        notices.erase()
    }

    // Getting around

    val top: FloorPage?
        get() = path.lastOrNull { !it.leaving }?.page

    fun open(page: FloorPage, lifting: Any? = null, from: Float? = null) {
        if (top != page) path += Stop(page, lifting, from, panel)
    }

    /** What a page is called on the way back to it. */
    fun name(page: FloorPage) =
        when (page) {
            is FloorPage.Item -> if (page.ref.kind == FloorItem.Kind.Trade) "Trade" else "Post"
            is FloorPage.Person -> people[page.id] ?: "Back"
            is FloorPage.Chat -> chats?.firstOrNull { it.id == page.id }?.name ?: "Chat"
            FloorPage.People -> "Find someone"
            FloorPage.Edit -> "Edit my page"
            FloorPage.MyPosts -> "My posts"
            is FloorPage.Request -> "This request"
            is FloorPage.ResourceLinks -> if (page.person == me?.id) "What shaped me" else "What shaped ${page.name}"
            else -> "Back"
        }

    /** Names of the people whose pages were opened. */
    val people = mutableMapOf<String, String>()

    fun isLifted(key: Any) = path.any { it.lifted == key }

    // Loading

    /** Runs something that talks to the server. Says what went wrong and returns false when it didn't work. */
    suspend fun attempt(work: suspend () -> Unit): Boolean =
        try {
            work()
            problem = null
            true
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (failure: Exception) {
            problem = words(failure)
            false
        }

    /** Someone else may have signed in since. */
    suspend fun enter() {
        if (service?.isOpen != true) return forget()
        try {
            val new = service.me()
            if (me != null && me?.id != new.id) forget()
            me = new
            away = false
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: Exception) {
            away = me == null
        }
    }

    private fun forget() {
        me = null
        items.clear()
        lists.clear()
        finished.clear()
        chats = null
        path.clear()
        away = false
        communityNeeds.forget()
        profileDetails.forget()
        notices.forget()
    }

    suspend fun sign() {
        if (attempt { service?.sign(RULES) }) me = me?.copy(signed = RULES)
    }

    suspend fun save(new: FloorMe): Boolean = attempt { service?.save(new) }.also { if (it) me = new }

    suspend fun save(photo: ByteArray) {
        attempt {
            service?.save(photo)
            me = service?.me() ?: me
        }
    }

    suspend fun load(scope: Scope, more: Boolean = false) {
        val service = service ?: return
        if (!loading.add(scope)) return
        try {
            val last = if (more) lists[scope]?.lastOrNull()?.let { items[it]?.at } else null
            if (more && (last == null || scope in finished)) return
            val worked = attempt {
                val new = service.feed(following = scope == Scope.Following, before = last)
                keep(new)
                if (new.size < PAGE) finished += scope else finished -= scope
                val old = if (more) lists[scope].orEmpty() else emptyList()
                lists[scope] = old + new.map { it.ref }.filter { it !in old }
            }
            if (!worked && scope !in lists) lists[scope] = emptyList()
        } finally {
            loading -= scope
        }
    }

    suspend fun loadChats() {
        val service = service ?: return
        if (!attempt { chats = service.chats() }) chats = chats ?: emptyList()
    }

    /** Looks for new messages for the mark on the tab. Nobody asked it to, so it says nothing when it can't. */
    suspend fun checkForMessages() {
        val service = service ?: return
        try {
            chats = service.chats()
        } catch (stopped: CancellationException) {
            throw stopped
        } catch (_: Exception) {
            // The next look is a minute away.
        }
    }

    /** Someone has written since this trader last looked. */
    val waiting
        get() = chats.orEmpty().any(::isNew)

    /** Something new of this trader's own goes in at the top, and the rest moves down for it. */
    suspend fun arrive() {
        val new =
            try {
                service?.feed()
            } catch (stopped: CancellationException) {
                throw stopped
            } catch (_: Exception) {
                null
            } ?: return
        keep(new)
        arrived++
        val refs = new.map { it.ref }
        lists[Scope.Everyone] = refs + lists[Scope.Everyone].orEmpty().filter { it !in refs && items[it]?.by != me?.id }
    }

    fun keep(new: List<FloorItem>) {
        for (item in new) items[item.ref] = item
    }

    suspend fun thread(ref: FloorItem.Ref): FloorThread? = service?.thread(ref)?.also { keep(listOf(it.item)) }

    // Doing

    /** Shows at once, and goes back if the server says no. */
    suspend fun props(ref: FloorItem.Ref) {
        val on = !(items[ref] ?: return).mine
        set(ref, on)
        if (!attempt { service?.props(ref, on) }) set(ref, !on)
    }

    private fun set(ref: FloorItem.Ref, on: Boolean) {
        val item = items[ref] ?: return
        if (item.mine != on) items[ref] = item.copy(mine = on, props = maxOf(0, item.props + if (on) 1 else -1))
    }

    /** Takes something off this trader's screen. */
    fun drop(ref: FloorItem.Ref) {
        for (scope in lists.keys.toList()) lists[scope] = lists[scope].orEmpty() - ref
    }

    fun drop(person: String) {
        blocked(person)
        for (scope in lists.keys.toList()) lists[scope] = lists[scope].orEmpty().filter { items[it]?.by != person }
        chats = chats?.filter { it.group || it.people.firstOrNull()?.id != person }
    }

    // Chats

    /** Groups this trader is in with someone. */
    fun groups(person: String) = chats.orEmpty().filter { chat -> chat.group && chat.people.any { it.id == person } }

    /** Leaves a group, or takes someone out of one this trader made. */
    suspend fun part(chat: FloorChat, person: String): Boolean {
        val me = me ?: return false
        if (!attempt { service?.take(if (chat.mine) person else me.id, chat.id) }) return false
        chats =
            if (chat.mine)
                chats?.map {
                    if (it.id == chat.id) it.copy(people = it.people.filter { who -> who.id != person }) else it
                }
            else chats?.filter { it.id != chat.id }
        return true
    }

    fun isNew(chat: FloorChat): Boolean {
        val last = chat.last ?: return false
        return last.by != me?.id && last.at.toEpochMilli() > (seen[chat.id] ?: 0)
    }

    fun saw(message: FloorMessage, chat: String) {
        val at = message.at.toEpochMilli()
        if (at > (seen[chat] ?: 0)) {
            seen[chat] = at
            // Only which chats look new, so nothing is lost if the phone is full.
            try {
                kept.parentFile?.mkdirs()
                kept.writeText(json.encodeToString(reading, seen.toMap()))
            } catch (_: IOException) {}
        }
        chats = chats?.map {
            if (it.id == chat && (it.last == null || it.last!!.at < message.at))
                it.copy(last = message, at = message.at)
            else it
        }
    }

    companion object {
        /** The rules a trader signs once. Raise the number when the words change, and everyone signs again. */
        const val RULES = 1
        /** How many the server sends at a time. */
        private const val PAGE = 30
        private val reading = MapSerializer(String.serializer(), Long.serializer())

        /** What went wrong, for the trader. */
        fun words(failure: Exception) =
            when (failure) {
                is Server.Failure.Unreachable -> "No connection. Nothing was sent."
                is Server.Failure.Refused -> "That isn’t allowed any more."
                is Server.Failure.NotThere -> NOT_THERE
                is Server.Failure.TurnedDown ->
                    when (failure.status) {
                        404 -> NOT_THERE
                        409 -> "Someone already has that name."
                        412 -> "That’s as many as fit. Take one down first."
                        422 -> "There’s a word in that we don’t allow here."
                        423 -> "You can’t post on the Floor any more."
                        429 -> "That was a lot at once. Wait a minute, then try again."
                        else -> BROKEN
                    }
                else -> BROKEN
            }

        private const val NOT_THERE = "That isn’t there any more."
        private const val BROKEN = "Something went wrong on our side. Try again later."
    }
}

/** Follows or unfollows someone in a list. Shows at once, and goes back if it didn't work. */
suspend fun Floor.follow(person: FloorPerson, change: ((List<FloorPerson>) -> List<FloorPerson>) -> Unit) {
    fun set(on: Boolean) = change { people -> people.map { if (it.id == person.id) it.copy(following = on) else it } }
    set(!person.following)
    if (!attempt { service?.follow(person.id, !person.following) }) set(person.following)
}

/** Runs something nobody asked for, so nothing is said when it fails. The page is whole without it. */
suspend fun tryQuietly(work: suspend () -> Unit) {
    try {
        work()
    } catch (stopped: CancellationException) {
        throw stopped
    } catch (_: Exception) {
        // The next visit asks again.
    }
}
