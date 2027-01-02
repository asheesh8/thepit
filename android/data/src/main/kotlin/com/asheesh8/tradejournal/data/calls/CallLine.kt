package com.asheesh8.tradejournal.data.calls

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch

/**
 * Keeps one connection to each person in a call. The same rules as the website's: of any two people, the one whose id
 * comes first makes the offer, and gives way if both speak at once.
 */
class CallLine(
    private val me: String,
    scope: CoroutineScope,
    private val send: (CallSignal) -> Unit,
    private val makePeer: (person: String, report: (CallPeer.News) -> Unit) -> CallPeer,
) {
    /** What is known about the connection to one person. */
    private class Link(val peer: CallPeer) {
        /** Candidates that came before the other side said what it can do. */
        var early = emptyList<CallCandidate>()
        var hasHeardSession = false
        /** What the connection is locked with. A new one means they came back with a new one. */
        var key: String? = null
        var myOffer: CallSession? = null
        /** Something changed while an offer was still open, so another one follows. */
        var wantsOffer = false
    }

    private val links = mutableMapOf<String, Link>()
    /** Candidates of people there is no connection to yet. */
    private val early = mutableMapOf<String, List<CallCandidate>>()
    private val refusals = mutableMapOf<String, Int>()
    /** People I blocked. They and I get no connection, also when we're in the same group. */
    private val shutOut = mutableSetOf<String>()
    /** The stream my shared screen is in, told to everyone who comes in later too. */
    private var myScreen: String? = null
    private var isOver = false
    private val jobs = Channel<suspend () -> Unit>(Channel.UNLIMITED)

    var onState: (person: String, state: CallPeer.State) -> Unit = { _, _ -> }
    var onScreen: (person: String, stream: String, isOn: Boolean) -> Unit = { _, _, _ -> }
    var onLeft: (person: String) -> Unit = {}

    /** One thing at a time, in the order it arrived. */
    private val worker = scope.launch { for (job in jobs) job() }

    val people
        get() = links.keys.toSet()

    fun stateOf(person: String) = links[person]?.peer?.state

    /** Says I'm here. The goodbye first clears what is left of a call that was cut off. */
    fun enter() {
        say(CallSignal.Left)
        say(CallSignal.Ready)
    }

    fun leave() {
        if (isOver) return
        isOver = true
        worker.cancel()
        say(CallSignal.Left)
        for (link in links.values) link.peer.close()
        links.clear()
    }

    /** Says that one of my streams is a screen, or that it's over. */
    fun share(stream: String, isOn: Boolean) {
        myScreen = stream.takeIf { isOn }
        say(if (isOn) CallSignal.ScreenStarted(stream) else CallSignal.ScreenStopped(stream))
    }

    /** My camera or screen came or went, so every connection gets what's missing. */
    fun bringMine() {
        for (link in links.values) link.peer.bringMine()
    }

    fun shutOut(people: Set<String>) {
        shutOut += people
        for (person in people) {
            if (person !in links) continue
            say(CallSignal.Left, person)
            drop(person)
            onLeft(person)
        }
    }

    /** Who is in the call, as the server sees it. */
    fun see(people: Set<String>) {
        for (person in people) if (me < person) work { reach(person) }
    }

    fun hear(signal: CallSignal) {
        if (signal.from == me || signal.to != null && signal.to != me) return
        work { handle(signal) }
    }

    private fun work(job: suspend () -> Unit) {
        jobs.trySend(job)
    }

    private fun say(body: CallSignal.Body, to: String? = null) = send(CallSignal(me, to, body))

    private fun reach(person: String) {
        if (person in shutOut) return
        if (stateOf(person) == CallPeer.State.Closed) drop(person)
        if (person !in links) link(person).peer.bringMine()
    }

    private fun link(person: String): Link =
        links.getOrPut(person) {
            Link(makePeer(person) { news -> hearFrom(person, news) }).also {
                it.early = early.remove(person).orEmpty()
            }
        }

    private fun drop(person: String) {
        links.remove(person)?.peer?.close()
        early.remove(person)
    }

    private fun hearFrom(person: String, news: CallPeer.News) {
        if (isOver || person !in links) return
        when (news) {
            CallPeer.WantsOffer -> work { offer(person) }
            is CallPeer.FoundCandidate -> say(CallSignal.Candidate(news.candidate), person)
            is CallPeer.Changed -> {
                // Only one side restarts, or the two restarts trip over each other.
                val isMyTurn = me < person
                if (news.state == CallPeer.State.Lost && isMyTurn) links[person]?.peer?.restart()
                onState(person, news.state)
            }
        }
    }

    private suspend fun offer(person: String) {
        val link = links[person] ?: return
        if (!link.peer.isSettled) {
            link.wantsOffer = true
            return
        }
        link.wantsOffer = false
        try {
            val session = link.peer.makeOffer()
            if (links[person] !== link) return
            link.myOffer = session
            say(CallSignal.Offer(session), person)
        } catch (_: CallPeer.Confused) {
            // It was closed in the meantime, or asks for an offer again by itself.
        }
    }

    private suspend fun handle(signal: CallSignal) {
        val person = signal.from
        if (person in shutOut) return
        when (val body = signal.body) {
            CallSignal.Ready -> welcome(person)
            CallSignal.Left -> {
                drop(person)
                onLeft(person)
            }
            is CallSignal.ScreenStarted -> onScreen(person, body.stream, true)
            is CallSignal.ScreenStopped -> onScreen(person, body.stream, false)
            is CallSignal.Offer -> takeOffer(person, body.session)
            is CallSignal.Answer -> takeAnswer(person, body.session)
            is CallSignal.Candidate -> takeCandidate(person, body.candidate)
        }
    }

    private fun welcome(person: String) {
        myScreen?.let { say(CallSignal.ScreenStarted(it), person) }
        val link = links[person]
        if (link != null && link.peer.state != CallPeer.State.Closed) {
            // They may have come in after my offer went out, and never heard it.
            val offer = link.myOffer
            if (!link.peer.isSettled && offer != null) say(CallSignal.Offer(offer), person)
            return
        }
        drop(person)
        if (me < person) reach(person)
    }

    private suspend fun takeOffer(person: String, session: CallSession) {
        val known = links[person]?.key
        if (known != null && known != session.key) drop(person)
        val link = link(person)
        val isClash = !link.peer.isSettled
        // The one whose id comes first gives way. That is them, so my own offer stands.
        if (isClash && person < me) return
        try {
            link.peer.take(session)
            link.key = session.key
            link.peer.bringMine()
            val answer = link.peer.makeAnswer()
            if (links[person] !== link) return
            say(CallSignal.Answer(answer), person)
            catchUp(link)
        } catch (_: CallPeer.Confused) {
            return startOver(person, link)
        }
        // My own offer gave way, so what it was for is offered again.
        if (isClash) offer(person)
    }

    private suspend fun takeAnswer(person: String, session: CallSession) {
        val link = links[person] ?: return
        if (link.peer.isSettled) return
        val known = link.key
        if (known != null && known != session.key) return startOver(person, link)
        try {
            link.peer.take(session)
            link.key = session.key
            catchUp(link)
        } catch (_: CallPeer.Confused) {
            return startOver(person, link)
        }
        if (link.wantsOffer) offer(person)
    }

    private suspend fun takeCandidate(person: String, candidate: CallCandidate) {
        val link = links[person]
        when {
            link == null -> early[person] = early[person].orEmpty() + candidate
            link.hasHeardSession -> add(candidate, link)
            else -> link.early += candidate
        }
    }

    private suspend fun catchUp(link: Link) {
        link.hasHeardSession = true
        val waiting = link.early
        link.early = emptyList()
        for (candidate in waiting) add(candidate, link)
    }

    private suspend fun add(candidate: CallCandidate, link: Link) {
        try {
            link.peer.add(candidate)
        } catch (_: CallPeer.Confused) {
            // One way less to reach them. There are others.
        }
    }

    /** The words made no sense to this connection, so both start over with a new one. */
    private fun startOver(person: String, link: Link) {
        if (links[person] !== link) return
        drop(person)
        val times = (refusals[person] ?: 0) + 1
        refusals[person] = times
        if (times > MOST_REFUSALS) return
        say(CallSignal.Left, person)
        say(CallSignal.Ready, person)
        if (me < person) reach(person)
    }

    private companion object {
        const val MOST_REFUSALS = 3
    }
}
