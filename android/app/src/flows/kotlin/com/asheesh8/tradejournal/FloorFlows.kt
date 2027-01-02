package com.asheesh8.tradejournal

import kotlin.math.floor
import kotlinx.coroutines.launch
import org.junit.Test

/** The Floor and the chats, with made-up people. Runs on a computer and on Android phones. */
abstract class FloorFlows {
    abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    private fun Stage.floor(vararg extra: String) {
        launch("-demo", "-signed", "-floor", *extra)
        tab("Floor")
    }

    @Test
    fun readingAndReplying() = on {
        floor()
        says("No trade is a trade.")
        offers("Say something")
        shot("100-feed")
        open("I lost $150")
        says("Walk away for a bit")
        shot("102-post")
        tap("Call it out")
        says("I call this")
        shot("103-call-out")
        tap("a good loss")
        write("You knew it.", into = "Because")
        shot("104-because")
        tap("Say it")
        says("You knew it.")
        shot("105-called")
        tap("Reply")
        write("See you at the open.", into = "What do you want to say?")
        shot("106-replying")
        tap("Reply")
        says("See you at the open.")
        shot("107-replied")
        goBack()
        offers("Reply, 4 replies")
        tap("Props, 4")
        offers("Props, 5, given")
        up()
        shot("101-chart")
    }

    @Test
    fun posting() = on {
        floor()
        tap("Say something")
        shot("110-write-empty")
        write("kys", into = "What happened?")
        tap("Post it")
        says("There’s a word in that")
        write("Two trades, then out.", into = "What happened?")
        shot("111-write")
        tap("Post it")
        says("Two trades, then out.")
        shot("112-posted")
        open("Two trades, then out.")
        tap("More")
        offers("Take it down")
        shot("112b-take-down")
        tap("Take it down")
        gone("Two trades, then out.")
    }

    @Test
    fun sharingATrade() = on {
        launch("-demo", "-signed", "-floor")
        tab("Journal")
        tapStarting("I lost $75")
        tap("Share it")
        says("Everyone on the Floor will see this")
        shot("113-share")
        tap("Share it")
        says("I lost $75")
        shot("114-shared")
    }

    @Test
    fun people() = on {
        floor()
        tap("Find someone")
        says("lena_es")
        shot("115-people")
        tap("lena_es")
        says("12 of 13")
        shot("116-person")
        tap("Follow back")
        offers("Following")
        offers("Message")
        shot("117-followed")
        tap("More")
        shot("118-block")
        tap("Block lena_es")
        says("We don’t see each other")
        shot("119-blocked")
        goBack()
        gone("lena_es")
        goBack()
        tap("My page")
        says("stuck to the plan")
        shot("120-me")
        open("Edit my page")
        shot("121-edit")
        tapStarting("About me")
        write("Sweeps only.", into = "How I trade, in a line or two")
        shot("122-about")
        tap("Keep it")
        says("Sweeps only.")
        tap("See it as others do")
        says("Sweeps only.")
        says("Posts")
        shot("123-as-others")
        goBack()
        goBack()
        tap("My posts")
        offers("Props, 0")
        shot("123b-my-posts")
    }

    @Test
    fun followingNobody() = on {
        floor("-nobody")
        part("Following")
        says("I don’t follow")
        shot("124-nobody")
        tap("Follow")
        tap("See what they’ve said")
        gone("I don’t follow")
        shot("125-somebody")
    }

    @Test
    fun aNewMessageShowsBeforeChatsIsOpened() = on {
        launch("-demo", "-signed", "-floor")
        offers("Chats, something new")
        shot("129-new-message")
    }

    @Test
    fun chats() = on {
        floor()
        tab("Chats")
        says("NY open crew")
        shot("130-chats")
        open("holding you to that")
        says("Not touching it till it sweeps")
        shot("131-chat")
        write("It swept.", into = "Message marcus")
        tap("Send")
        says("It swept.")
        shot("132-sent")
        goBack()
        tap("New chat")
        tap("dee_trades")
        tap("kofi")
        shot("133-new-chat")
        tap("Name the group")
        write("Two trades", into = "The group’s name")
        tap("Open the group")
        says("Two trades")
        shot("134-group")
    }

    @Test
    fun reporting() = on {
        floor()
        open("I lost $150")
        tap("More")
        says("wrote something that’s")
        shot("136-report")
        tap("harassing someone")
        says("They answer within a day")
        shot("137-reported")
        tap("Block marcus too")
        says("We’re both still in")
        shot("138-shared-group")
        tap("Leave it")
        gone("We’re both still in")
        goBack()
        says("No trade is a trade.")
        gone("I lost $150")
        tab("Chats")
        says("dee_trades")
        gone("marcus")
        gone("NY open crew")
    }

    @Test
    fun rulesAndLargestText() =
        on(largeText = true) {
            floor("-unsigned")
            says("the trade, not the trader")
            shot("140-rules")
            hold()
            // On a small phone the first post fills the page.
            says("Shared a trade")
            shot("141-large-feed")
            open("I lost $150")
            shot("142-large-post")
            goBack()
            tab("Chats")
            shot("143-large-chats")
            open("holding you to that")
            shot("144-large-chat")
        }

    @Test
    fun night() = on {
        night(true)
        try {
            floor()
            says("No trade is a trade.")
            shot("N6-feed")
            tab("Chats")
            open("holding you to that")
            shot("N7-chat")
            quit()
        } finally {
            night(false)
        }
    }
}
