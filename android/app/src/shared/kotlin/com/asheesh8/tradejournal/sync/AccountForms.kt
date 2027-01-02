package com.asheesh8.tradejournal.sync

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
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
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.sync.SignInProblem
import com.asheesh8.tradejournal.data.sync.SignUp
import com.asheesh8.tradejournal.data.sync.cleanUsername
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Asking
import com.asheesh8.tradejournal.shared.Fill
import com.asheesh8.tradejournal.shared.Line
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Main
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.Tray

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
                else if (failed == SignInProblem.Wrong || failed is SignInProblem.Said) password = ""
            }
    }
    Asking("Sign in", listOf(app("I’m"), if (name.isEmpty()) blank else mine(name)), 64, done) {
        Tray(form.problem ?: "The same as on the website.") {
            Field("Email or username", typed, Fill.Name, focus = true, next = true) { typed = it }
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) {
                    Field("Password", password, Fill.Password, done = { go() }) { password = it }
                }
                Small("I forgot it") { forgot = true }
            }
            Main(if (form.working) "Signing in" else "Sign in", Modifier.padding(vertical = 12.dp), ready, { go() })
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
                Field("Email", typed, Fill.Email, focus = true, done = { go() }) { typed = it }
                Main(
                    if (form.working) "Sending" else "Send me a link",
                    Modifier.padding(vertical = 12.dp),
                    ready,
                    { go() },
                )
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
fun SignUpView(done: () -> Unit) {
    val form = rememberForm()
    var at by rememberSaveable { mutableStateOf(Making.Name) }
    var name by rememberSaveable { mutableStateOf("") }
    val email = rememberSaveable { mutableStateOf("") }
    val password = remember { mutableStateOf("") }
    when (at) {
        Making.Name -> ChooseName(form, name, { name = it }, done) { at = Making.Rest }
        Making.Rest ->
            EmailAndPassword(
                form,
                name,
                email,
                password,
                back = {
                    form.problem = null
                    at = Making.Name
                },
                done,
            ) {
                at = Making.Email
            }
        Making.Email ->
            Asking(
                "New account",
                listOf(app("One more thing: I open the link sent to"), mine("${email.value.trim()}.")),
                50,
                done,
            ) {
                Tray("Then I sign in here.") { Main("Done", Modifier.padding(vertical = 12.dp), onClick = done) }
            }
    }
}

@Composable
private fun ChooseName(form: Form, name: String, change: (String) -> Unit, leave: () -> Unit, next: () -> Unit) {
    val sync = LocalPit.current.sync
    val app = LocalPlatform.current.appName
    val ready = name.length >= 3 && !form.working
    fun check() {
        if (ready)
            form.ask {
                form.problem = sync.isTaken(name)?.words(app)
                if (form.problem == null) next()
            }
    }
    val button =
        when {
            form.working -> "Checking"
            name.length < 3 -> "At least 3 letters"
            else -> "Next"
        }
    Asking("New account", listOf(app("Call me"), if (name.isEmpty()) blank else mine(name)), 84, leave) {
        Tray(form.problem ?: "Other traders see this name on the website. Letters, numbers and _.") {
            Field("Username", name, Fill.Name, focus = true, done = { check() }) {
                change(cleanUsername(it))
                form.problem = null
            }
            Main(button, Modifier.padding(vertical = 12.dp), ready, { check() })
        }
    }
}

@Composable
private fun EmailAndPassword(
    form: Form,
    name: String,
    typedEmail: MutableState<String>,
    typedPassword: MutableState<String>,
    back: () -> Unit,
    done: () -> Unit,
    checkEmail: () -> Unit,
) {
    val sync = LocalPit.current.sync
    val app = LocalPlatform.current.appName
    var email by typedEmail
    var password by typedPassword
    val ready = '@' in email && password.isNotEmpty() && !form.working
    fun make() {
        if (ready)
            form.ask {
                when (val made = sync.signUp(name, email.trim(), password)) {
                    SignUp.SignedIn -> done()
                    SignUp.CheckEmail -> checkEmail()
                    is SignUp.Failed -> form.problem = made.why.words(app)
                }
            }
    }
    Asking("New account", listOf(app("I’m"), mine("$name.")), 64, done, back) {
        Tray(form.problem ?: "How I’ll sign in, here and on the website.") {
            Field("Email", email, Fill.Email, focus = true, next = true) { email = it }
            Field("New password", password, Fill.NewPassword, done = { make() }) { password = it }
            Main(
                if (form.working) "Making it" else "Make my account",
                Modifier.padding(vertical = 12.dp),
                ready,
                { make() },
            )
        }
    }
}
