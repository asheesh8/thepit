package com.asheesh8.tradejournal

import org.junit.Test

/** Community Needs, badges, and the whys and links on people's pages, with made-up people. */
abstract class NeedsFlows {
    abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    // Community Needs

    @Test
    fun askingForSomething() = on {
        openCommunityNeeds()
        shot("161-needs")
        tap("Me too 6")
        offers("Me too 7")
        shot("162-me-too")
        tap("Ask for something")
        shot("163-ask-empty")
        write("a widget", into = "to filter my log")
        says("Already asked for")
        shot("164-already-asked")
        write("a widget for London open", into = "to filter my log")
        tap("Next")
        write("I sleep through it.", into = "I trade London")
        shot("165-because")
        tap("Ask for it")
        says("A widget for London open")
        says("I asked")
        shot("166-asked")
    }

    @Test
    fun takingMyOwnDown() = on {
        openCommunityNeeds()
        tap("Ask for something")
        write("a darker version", into = "to filter my log")
        tap("Next")
        tap("Ask without a reason")
        open("A darker version")
        says("Asked for this")
        shot("167-mine")
        tap("More")
        tap("Take it down")
        says("goes with it")
        shot("167b-take-down")
        tap("Take it down")
        gone("A darker version")
        says("See my trades by session")
    }

    @Test
    fun readingAndReportingARequest() = on {
        openCommunityNeeds()
        open("Bring trades in")
        says("Typing twelve trades")
        shot("168-request")
        tap("More")
        tap("Report")
        says("wrote something that’s")
        tap("selling something")
        says("They answer within a day")
        tap("That’s enough")
        gone("Bring trades in")
        part("Built")
        says("9 wanted it")
        shot("169-built")
        part("Not now")
        says("Copy trades")
        goBack()
        says("Learn to journal")
    }

    @Test
    fun theOwnerDecides() = on {
        openCommunityNeeds("-owner")
        open("A widget with")
        tap("More")
        tap("Change its status")
        shot("170-status")
        tap("Being built")
        says("Being built")
        shot("171-owner")
    }

    // Why I trade

    @Test
    fun writingWhyITrade() = on {
        openMyPage()
        shot("172-my-page")
        tap("Why I trade")
        shot("173-why-empty")
        write("to be home when my daughter gets out of school", into = "to buy a house")
        shot("174-why-writing")
        tap("Keep it")
        says("Nobody else sees it.")
        shot("175-why")
        goBack()
        open("Badges")
    }

    @Test
    fun showingMyWhyToOthers() = on {
        openMyPage("-why")
        tap("Why I trade")
        tap("Show it on my page")
        says("It’s on my page too.")
        goBack()
        open("Edit my page")
        tap("See it as others do")
        offers("Why me_trading trades")
        shot("176-seen-by-others")
        goBack()
        goBack()
        tap("Why I trade")
        tap("Change it")
        tap("Delete it")
        open("Edit my page")
        tap("See it as others do")
        says("stuck to the plan")
        gone("Why me_trading trades")
    }

    @Test
    fun theWhyBeforeSigning() = on {
        launch("-why", "-ready")
        says("I do this to be home")
        shot("177-sign")
        hold()
        offers("Start the day")
        says("I do this to be home")
        shot("178-signed")
    }

    @Test
    fun signingWithoutAWhy() = on {
        launch("-ready")
        offers("Sign")
        gone("I do this")
    }

    // Badges and links

    @Test
    fun badges() = on {
        openMyPage()
        open("Badges")
        says("Next one")
        // 20 days closed already says it.
        gone("1 day closed")
        shot("179-badges")
        open("more to earn")
        says("so far")
        shot("180-badges-rest")
        goBack()
        says("Next one")
    }

    @Test
    fun whySomeoneElseTrades() = on {
        launch("-demo", "-signed", "-floor")
        tab("Floor")
        tap("Find someone")
        tap("lena_es")
        offers("Why lena_es trades")
        shot("182-person")
        tap("Why lena_es trades")
        says("to be home when")
        says("Trading in the Zone")
        shot("183-links")
        tap("Report: Trading in the Zone")
        tap("selling something")
        tap("That’s enough")
        gone("Trading in the Zone")
        goBack()
        offers("Why lena_es trades")
    }

    @Test
    fun addingWhatShapedMe() = on {
        openMyPage()
        open("Edit my page")
        shot("184-edit")
        tap("What shaped me")
        says("A video, a book, a teacher.")
        shot("185-links-empty")
        tap("Add something")
        cannot("Next")
        write("youtube.com/watch?v=abc", into = "youtube.com/…")
        shot("186-address")
        tap("Next")
        write("Marking up a chart", into = "the mentorship")
        tap("Next")
        says("on youtube.com is")
        shot("187-category")
        tap("a teacher")
        says("Teacher on youtube.com")
        shot("188-my-links")
        tap("Take it off: Marking up a chart")
        says("A video, a book, a teacher.")
    }

    // Signed out, and Settings

    @Test
    fun myPageWhileSignedOut() = on {
        launch("-demo", "-signed", "-server")
        shot("190-corner-signed-out")
        tap("My page")
        offers("Sign in")
        offers("Why I trade")
        gone("stuck to the plan")
        shot("191-my-page-signed-out")
        tap("Sign in")
        offers("Make an account")
        goBack()
        tap("Settings")
        gone("Sign out")
        shot("192-settings-signed-out")
        tap("My account and data")
        shot("193-account-and-data")
    }

    // For everyone

    @Test
    fun theLargestText() =
        on(largeText = true) {
            openCommunityNeeds("-why")
            shot("194-large-needs")
            open("See my trades by session")
            shot("195-large-request")
            goBack()
            goBack()
            goBack()
            open("Badges")
            shot("196-large-badges")
            goBack()
            tap("Why I trade")
            shot("197-large-why")
            tap("Change it")
            shot("198-large-writing")
        }

    @Test
    fun night() = on {
        night(true)
        try {
            openCommunityNeeds()
            shot("N8-needs")
            goBack()
            goBack()
            open("Badges")
            shot("N9-badges")
            quit()
        } finally {
            night(false)
        }
    }

    private fun Stage.openMyPage(vararg extra: String) {
        launch("-demo", "-signed", "-floor", *extra)
        tap("My page")
        offers("Why I trade")
    }

    private fun Stage.openCommunityNeeds(vararg extra: String) {
        openMyPage(*extra)
        tap("Settings")
        says("Learn to journal")
        shot("160-settings")
        tap("Community Needs")
        says("See my trades by session")
    }
}
