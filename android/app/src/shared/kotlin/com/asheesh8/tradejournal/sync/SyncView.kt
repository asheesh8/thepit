package com.asheesh8.tradejournal.sync

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.sync.SignInProblem
import com.asheesh8.tradejournal.data.sync.SignUp
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.floor.Hair
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.Foot
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.Linked
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Words
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private enum class Way {
    SignIn,
    SignUp,
    Delete,
}

/** One thing at a time with the account, and what to say when it didn't work. */
private class AccountWork(private val pit: Pit) {
    private var isWorking = false

    /** Said once, when something the trader tapped didn't work. */
    var problem by mutableStateOf<String?>(null)
        private set

    fun run(ifItFails: String? = null, job: suspend () -> Boolean) {
        if (isWorking) return
        isWorking = true
        problem = null
        pit.work {
            if (!job()) problem = ifItFails
            isWorking = false
        }
    }
}

/**
 * The trader's ThePit account: what goes there, and how to stop it. The parts of this page each ask [LocalPit] for the
 * sync. Handed over as a parameter it is always the same object, and then Compose sees no reason to draw them again.
 */
@Composable
fun SyncView() {
    val pit = LocalPit.current
    val sync = pit.sync
    val work = remember { AccountWork(pit) }
    var way by rememberSaveable { mutableStateOf<Way?>(null) }
    val goBack = { way = null }
    // Signing in can finish while a tablet is being turned.
    val isDone = sync.isOn && (way == Way.SignIn || way == Way.SignUp)
    if (isDone) LaunchedEffect(Unit) { way = null }
    when (way) {
        Way.SignIn -> SignInView(goBack)
        Way.SignUp -> SignUpView(goBack)
        Way.Delete -> DeleteAccountPage(work, goBack)
        null ->
            BlocksPage("${LocalPlatform.current.appName} account", { WhatToDo(work) { way = it } }) {
                if (sync.isOn) WhatIsSent(work) { way = Way.Delete } else Off()
            }
    }
}

@Composable
private fun DeleteAccountPage(work: AccountWork, goBack: () -> Unit) {
    val sync = LocalPit.current.sync
    val name = LocalPlatform.current.appName
    LocalPlatform.current.Back(true, goBack)
    HoldPage(
        listOf(
            app("Delete"),
            mine("my $name account"),
            app("and everything in it on the website: my trades, posts and pictures. What’s on this phone stays here."),
        ),
        50f,
        "Hold to delete",
        "Hold to delete",
        "Can’t hold? Tap here instead",
        { work.run("Couldn’t reach $name. My account is still there.") { sync.deleteAccount().also { goBack() } } },
    ) {
        TopBar("$name account") { Small("Cancel", onClick = goBack) }
    }
}

@Composable
private fun WhatToDo(work: AccountWork, go: (Way) -> Unit) {
    val sync = LocalPit.current.sync
    if (sync.isOn)
        Button("Send now") {
            work.run {
                sync.now(everything = true)
                true
            }
        }
    else {
        Button("Sign in") { go(Way.SignIn) }
        // This phone already holds someone's journal when they are only signed out.
        if (sync.known == null) Linked("Make an account", Modifier.fillMaxWidth()) { go(Way.SignUp) }
    }
    Gap(4)
}

@Composable
private fun WhatIsSent(work: AccountWork, delete: () -> Unit) {
    val sync = LocalPit.current.sync
    val name = LocalPlatform.current.appName
    work.problem?.let { Block(marked = true) { Said(it) } }
    Block {
        Words(status(sync), 22, Modifier.padding(14.dp))
        Hair()
        CheckInsChoice(work)
    }
    if (sync.website.trades(besides = LocalPit.current.ledger.book.trades).isNotEmpty())
        Block { Said("Trades I wrote on the website are in my journal too. They don’t count toward my stop.") }
    Block {
        Detail("Sign out", first = true, symbol = Symbol.Leave) {
            work.run {
                sync.signOut()
                true
            }
        }
        Detail("Delete my $name account", symbol = Symbol.Bin, open = delete)
    }
}

/** They say more about the trader than trades do, so they only go when the trader says so. */
@Composable
private fun CheckInsChoice(work: AccountWork) {
    val sync = LocalPit.current.sync
    val name = LocalPlatform.current.appName
    val areSent = sync.known?.checkIns == true
    Said(
        if (areSent)
            "My check-ins go too: sleep, mood, arguments, and whether I was drinking, high or sick. If I stop, they’re taken out of my account and stay here."
        else
            "My check-ins aren’t sent. They say how I slept, how I felt, and whether I was drinking, high or sick. $LOST"
    )
    Foot(if (areSent) "Stop sending my check-ins" else "Send my check-ins too") {
        work.run("Couldn’t reach $name. Nothing has changed.") { sync.send(!areSent) }
    }
}

private const val LOST = "If I lose this phone, only its own backup can bring them back."

@Composable
private fun Off() {
    val sync = LocalPit.current.sync
    val name = LocalPlatform.current.appName
    Block {
        Words(
            if (sync.trouble == Sync.Trouble.SignedOut) listOf(app("I’m signed out."), mine("Nothing is being sent."))
            else listOf(app("Keep a copy"), mine("in my $name account.")),
            25,
            Modifier.padding(14.dp),
        )
        Hair()
        Said(
            "My trades show in my journal on the website, where only I see them until I share one. A new phone gets everything back."
        )
        Hair()
        Said("Check-ins and chart pictures aren’t sent. $LOST I can choose to send the check-ins too.")
        Hair()
        Said("Other traders can’t see any of it. The people who run $name’s server could.")
    }
}

@Composable
private fun status(sync: Sync): List<Phrase> {
    val who = listOf(app("Signed in as"), mine("${sync.known?.email.orEmpty()}."))
    if (sync.trouble == Sync.Trouble.Offline)
        return who + app("No connection right now. What I write is kept here and sent later.")
    if (sync.trouble != null) return who + app("The last try didn’t work. Everything is still on this phone.")
    val at = sync.known?.at ?: return who
    val here = at.atZone(ZoneId.systemDefault())
    val today = here.toLocalDate() == Clock.now.atZone(ZoneId.systemDefault()).toLocalDate()
    return who +
        listOf(
            app("Last sent"),
            mine(
                (if (today) "" else DateTimeFormatter.ofPattern("MMM d, ", Locale.US).format(here)) +
                    LocalPlatform.current.time(at) +
                    "."
            ),
        )
}

/** What the trader reads, in place of the question. */
fun SignInProblem.words(app: String) =
    when (this) {
        SignInProblem.Wrong -> "That name and password don’t match."
        SignInProblem.Offline -> "Couldn’t reach $app. Try again when there’s a connection."
        is SignInProblem.SomeoneElse ->
            "This phone holds the journal of $email. Delete it under My data before signing in as someone else."
        SignInProblem.Unconfirmed -> "Open the link in the email from $app first, then sign in."
        SignInProblem.Taken -> "Someone already has that name."
        SignInProblem.EmailTaken -> "That email already has an account. Sign in instead."
        SignInProblem.EasyPassword -> "That password is too easy to guess. Try a longer one."
        SignInProblem.BadEmail -> "That email doesn’t look right."
        SignInProblem.TooMany -> "Too many tries. Wait a few minutes."
        is SignInProblem.Said -> words
        SignInProblem.Broken -> "Something went wrong on $app’s side. Try again later."
    }
