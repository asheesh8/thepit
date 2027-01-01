package com.asheesh8.tradejournal

import org.junit.Test

/** Signing in against a stand-in server that knows one password and one taken name. */
abstract class AccountFlows {
    protected abstract fun on(largeText: Boolean = false, play: Stage.() -> Unit)

    private fun Stage.toTheAccount(state: String) { tab("Review"); tap("Settings"); tap("ThePit account, $state") }

    @Test fun signingIn() = on {
        launch("-demo", "-signed", "-server")
        says("$300")
        toTheAccount("off"); says("Other traders"); shot("80-account-off")
        tap("Sign in"); cannot("Sign in")
        write("asia_high", into = "Email or username"); shot("81-sign-in")
        write("nope", into = "Password"); tap("Sign in"); says("Wrong username or password"); shot("82-wrong")
        write("correct", into = "Password"); tap("Sign in")
        says("Signed in as"); says("Last sent"); shot("83-account-on")
        tap("Send my check-ins too"); says("My check-ins go too"); shot("84-check-ins-too")
        tap("Done"); tap("My rules, 2"); says("first five minutes"); shot("85-rules")
        tap("Done"); tap("My data, here and in my account"); tap("Delete everything"); says("from my ThePit account"); shot("86-delete-both")
        tap("Cancel"); tap("Done")
        // What was written on the website is in the log, and the day's stop hasn't moved.
        tab("Log"); says("From the website"); shot("87-log")
        tap("−$400. Long NQ. From the website."); says("Written on the website"); shot("88-website-trade")
        tap("Done"); tab("Today"); says("$300"); shot("89-stop-not-moved")
        toTheAccount("on"); tap("Sign out"); says("Nothing is being sent"); shot("90-signed-out")
        check(!sees("Make an account"), "A phone that holds a journal offers a second account")
    }

    @Test fun makingAndDeletingAnAccount() = on {
        launch("-demo", "-signed", "-server")
        toTheAccount("off"); tap("Sign in"); tap("I forgot it")
        write("trader@example.com", into = "Email"); shot("93-forgot")
        tap("Send me a link"); says("a link is on its way"); shot("93b-link-sent")
        tap("Back to signing in"); tap("Cancel"); tap("Make an account")
        write("Taken", into = "Username", becomes = "taken"); tap("Next"); says("already has that name"); shot("94-taken")
        write("Asia High", into = "Username", becomes = "asiahigh"); shot("95-name")
        tap("Next"); write("trader@example.com", into = "Email"); write("correct", into = "New password"); shot("96-email-password")
        tap("Make my account"); says("Signed in as"); says("Trades I wrote on the website")
        tap("Delete my ThePit account"); says("What’s on this phone stays here"); shot("97-delete-account")
        hold()
        says("Keep a copy"); offers("Make an account"); shot("98-account-gone")
        tap("Done"); tab("Log"); offers("Log a trade"); check(!sees("−$400. Long NQ. From the website."), "The website's trade is still here"); shot("98b-log-still-here")
    }

    @Test fun deletingEverythingWhileSignedIn() = on {
        launch("-demo", "-signed", "-server")
        toTheAccount("off"); tap("Sign in")
        write("asia_high", into = "Email or username"); write("correct", into = "Password"); tap("Sign in"); says("Last sent")
        tap("Done"); tap("My data, here and in my account"); tap("Delete everything"); hold()
        offers("Check in"); tab("Log"); says("logged a trade")
        toTheAccount("off"); offers("Make an account")
    }

    /** Without a server the app says nothing about accounts. */
    @Test fun switchedOff() = on {
        launch("-demo", "-signed")
        tab("Review"); tap("Settings"); offers("My data, on this phone")
        check(!sees("ThePit account, off"), "The account shows without a server")
    }

    @Test fun largeText() = on(largeText = true) {
        launch("-demo", "-signed", "-server")
        toTheAccount("off"); shot("99-large-account-off"); tap("Sign in")
        write("asia_high", into = "Email or username"); shot("99-large-sign-in"); write("correct", into = "Password"); tap("Sign in"); says("Signed in as"); shot("99-large-account-on")
    }
}
