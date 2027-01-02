package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.rules.Clock
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private enum class Way {
    SignIn,
    SignUp,
    Delete,
}

/** The trader's ThePit account: what goes there, and how to stop it. */
@Composable
fun SyncView() {
    val pit = LocalPit.current
    val sync = pit.sync
    val name = LocalPlatform.current.appName
    var way by rememberSaveable { mutableStateOf<Way?>(null) }
    var working by remember { mutableStateOf(false) }
    /** Said once, when something the trader tapped didn't work. */
    var problem by remember { mutableStateOf<String?>(null) }
    fun work(failed: String? = null, job: suspend () -> Boolean) {
        if (working) return
        working = true
        problem = null
        pit.work {
            if (!job()) problem = failed
            working = false
        }
    }

    when (way) {
        // Signing in can finish while a tablet is being turned.
        Way.SignIn -> {
            if (sync.isOn) LaunchedEffect(Unit) { way = null }
            return SignInView { way = null }
        }
        Way.SignUp -> {
            if (sync.isOn) LaunchedEffect(Unit) { way = null }
            return SignUpView { way = null }
        }
        Way.Delete -> {
            LocalPlatform.current.Back(true) { way = null }
            return HoldPage(
                listOf(
                    app("Delete"),
                    mine("my $name account"),
                    app(
                        "and everything in it on the website: my trades, posts and pictures. What’s on this phone stays here."
                    ),
                ),
                50f,
                "Hold to delete",
                "Hold to delete",
                "Can’t hold? Tap here instead",
                {
                    work("Couldn’t reach $name. My account is still there.") {
                        sync.deleteAccount().also { way = null }
                    }
                },
            ) {
                TopBar("$name account") { Small("Cancel") { way = null } }
            }
        }
        null -> {}
    }

    Page(
        "$name account",
        {
            if (sync.isOn)
                Button("Send now") {
                    work {
                        sync.now(everything = true)
                        true
                    }
                }
            else {
                Button("Sign in") { way = Way.SignIn }
                // This phone already holds someone's journal when they are only signed out.
                if (sync.known == null) Linked("Make an account", Modifier.fillMaxWidth()) { way = Way.SignUp }
            }
            Gap(4)
        },
    ) {
        if (!sync.isOn) return@Page Off(sync)
        val checkIns = sync.known?.checkIns == true
        problem?.let { Block(marked = true) { Said(it) } }
        Block {
            Words(status(sync), 22, Modifier.padding(14.dp))
            Hair()
            Said(
                if (checkIns)
                    "My check-ins go too: sleep, mood, arguments, and whether I was drinking, high or sick. If I stop, they’re taken out of my account and stay here."
                else
                    "My check-ins aren’t sent. They say how I slept, how I felt, and whether I was drinking, high or sick. $LOST"
            )
            Foot(if (checkIns) "Stop sending my check-ins" else "Send my check-ins too") {
                work("Couldn’t reach $name. Nothing has changed.") { sync.send(!checkIns) }
            }
        }
        if (sync.website.trades(besides = pit.ledger.book.trades).isNotEmpty())
            Block { Said("Trades I wrote on the website are in my journal too. They don’t count toward my stop.") }
        Block {
            Detail("Sign out", first = true, symbol = Symbol.Leave) {
                work {
                    sync.signOut()
                    true
                }
            }
            Detail("Delete my $name account", symbol = Symbol.Bin) { way = Way.Delete }
        }
    }
}

private const val LOST = "If I lose this phone, only its own backup can bring them back."

@Composable
private fun Off(sync: Sync) {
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
private fun Sync.Problem.words(app: String) =
    when (this) {
        Sync.Problem.Wrong -> "That name and password don’t match."
        Sync.Problem.Offline -> "Couldn’t reach $app. Try again when there’s a connection."
        is Sync.Problem.SomeoneElse ->
            "This phone holds the journal of $email. Delete it under My data before signing in as someone else."
        Sync.Problem.Unconfirmed -> "Open the link in the email from $app first, then sign in."
        Sync.Problem.Taken -> "Someone already has that name."
        Sync.Problem.EmailTaken -> "That email already has an account. Sign in instead."
        Sync.Problem.EasyPassword -> "That password is too easy to guess. Try a longer one."
        Sync.Problem.BadEmail -> "That email doesn’t look right."
        Sync.Problem.TooMany -> "Too many tries. Wait a few minutes."
        is Sync.Problem.Said -> words
        Sync.Problem.Broken -> "Something went wrong on $app’s side. Try again later."
    }

@Composable
private fun Field(
    label: String,
    text: String,
    fill: Fill,
    focus: Boolean = false,
    next: Boolean = false,
    done: () -> Unit = {},
    set: (String) -> Unit,
) =
    Line(
        label,
        text,
        254,
        capitals = KeyboardCapitalization.None,
        focus = focus,
        next = next,
        fill = fill,
        size = 26,
        done = done,
        set = set,
    )

/**
 * What a form is waiting for, and what went wrong last time. The password is never written to the phone, so it isn't
 * kept with these.
 */
private class Form(private val pit: Pit) {
    var working by mutableStateOf(false)
    var problem by mutableStateOf<String?>(null)

    fun ask(job: suspend () -> Unit) {
        if (working) return
        working = true
        problem = null
        pit.work {
            job()
            working = false
        }
    }
}

@Composable
private fun rememberForm(): Form {
    val pit = LocalPit.current
    return remember { Form(pit) }
}

@Composable
fun SignInView(done: () -> Unit) {
    val sync = LocalPit.current.sync
    val app = LocalPlatform.current.appName
    val form = rememberForm()
    var typed by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var forgot by rememberSaveable { mutableStateOf(false) }
    val name = typed.trim()
    if (forgot) return ForgotView(name.takeIf { '@' in it }.orEmpty(), { forgot = false }, done)
    val ready = name.isNotEmpty() && password.isNotEmpty() && !form.working
    fun go() {
        if (ready)
            form.ask {
                val failed = sync.signIn(name, password)
                form.problem = failed?.words(app)
                if (failed == null) done()
                else if (failed == Sync.Problem.Wrong || failed is Sync.Problem.Said) password = ""
            }
    }
    Asking("Sign in", listOf(app("I’m"), if (name.isEmpty()) blank else mine(name)), 64, done) {
        Tray(form.problem ?: "The same as on the website.") {
            Field("Email or username", typed, Fill.Name, focus = true, next = true) { typed = it }
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Field("Password", password, Fill.Password, done = ::go) { password = it } }
                Small("I forgot it") { forgot = true }
            }
            Main(if (form.working) "Signing in" else "Sign in", Modifier.padding(vertical = 12.dp), ready, ::go)
        }
    }
}

/** Sends the email. The new password is chosen on the website, where the link leads. */
@Composable
private fun ForgotView(known: String, back: () -> Unit, cancel: () -> Unit) {
    val sync = LocalPit.current.sync
    val app = LocalPlatform.current.appName
    val form = rememberForm()
    var typed by rememberSaveable { mutableStateOf(known) }
    var sent by rememberSaveable { mutableStateOf(false) }
    val email = typed.trim()
    val ready = '@' in email && !form.working
    fun go() {
        if (ready)
            form.ask {
                form.problem = sync.forgot(email)?.words(app)
                sent = form.problem == null
            }
    }
    if (sent)
        Asking(
            "Sign in",
            listOf(
                app("If"),
                mine(email),
                app("has an account, a link is on its way. It opens the website, where I choose a new password."),
            ),
            50,
            cancel,
        ) {
            Tray("Then I sign in here with the new one.") {
                Main("Back to signing in", Modifier.padding(vertical = 12.dp), onClick = back)
            }
        }
    else
        Asking("Sign in", listOf(app("I forgot"), mine("my password.")), 64, cancel, back) {
            Tray(form.problem ?: "Where should the link go?") {
                Field("Email", typed, Fill.Email, focus = true, done = ::go) { typed = it }
                Main(if (form.working) "Sending" else "Send me a link", Modifier.padding(vertical = 12.dp), ready, ::go)
            }
        }
}

private enum class Making {
    Name,
    Rest,
    Email,
}

/** A new account: what to be called, then how to sign in. */
@Composable
private fun SignUpView(done: () -> Unit) {
    val sync = LocalPit.current.sync
    val app = LocalPlatform.current.appName
    val form = rememberForm()
    var at by rememberSaveable { mutableStateOf(Making.Name) }
    var name by rememberSaveable { mutableStateOf("") }
    var typed by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    val email = typed.trim()
    when (at) {
        Making.Name -> {
            val ready = name.length >= 3 && !form.working
            fun check() {
                if (ready)
                    form.ask {
                        form.problem = sync.isTaken(name)?.words(app)
                        if (form.problem == null) at = Making.Rest
                    }
            }
            Asking("New account", listOf(app("Call me"), if (name.isEmpty()) blank else mine(name)), 84, done) {
                Tray(form.problem ?: "Other traders see this name on the website. Letters, numbers and _.") {
                    Field("Username", name, Fill.Name, focus = true, done = ::check) {
                        name = Sync.username(it)
                        form.problem = null
                    }
                    Main(
                        if (form.working) "Checking" else if (name.length < 3) "At least 3 letters" else "Next",
                        Modifier.padding(vertical = 12.dp),
                        ready,
                        ::check,
                    )
                }
            }
        }
        Making.Rest -> {
            val ready = '@' in email && password.isNotEmpty() && !form.working
            fun make() {
                if (ready)
                    form.ask {
                        when (val made = sync.signUp(name, email, password)) {
                            Sync.SignUp.SignedIn -> done()
                            Sync.SignUp.CheckEmail -> at = Making.Email
                            is Sync.SignUp.Failed -> form.problem = made.why.words(app)
                        }
                    }
            }
            Asking(
                "New account",
                listOf(app("I’m"), mine("$name.")),
                64,
                done,
                {
                    form.problem = null
                    at = Making.Name
                },
            ) {
                Tray(form.problem ?: "How I’ll sign in, here and on the website.") {
                    Field("Email", typed, Fill.Email, focus = true, next = true) { typed = it }
                    Field("New password", password, Fill.NewPassword, done = ::make) { password = it }
                    Main(
                        if (form.working) "Making it" else "Make my account",
                        Modifier.padding(vertical = 12.dp),
                        ready,
                        ::make,
                    )
                }
            }
        }
        Making.Email ->
            Asking("New account", listOf(app("One more thing: I open the link sent to"), mine("$email.")), 50, done) {
                Tray("Then I sign in here.") { Main("Done", Modifier.padding(vertical = 12.dp), onClick = done) }
            }
    }
}
