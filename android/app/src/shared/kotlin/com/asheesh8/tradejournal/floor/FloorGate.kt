package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Foot
import com.asheesh8.tradejournal.shared.Ground
import com.asheesh8.tradejournal.shared.HoldPage
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Screen
import com.asheesh8.tradejournal.shared.Scrolling
import com.asheesh8.tradejournal.shared.Small
import com.asheesh8.tradejournal.shared.TopBar
import com.asheesh8.tradejournal.shared.Words
import com.asheesh8.tradejournal.sync.SignInView
import kotlin.math.floor

/**
 * Shows [page] to a trader who is signed in and has signed the Floor's rules, and the way to both to anyone else.
 * [headline] says what is behind it.
 */
@Composable
fun FloorGate(top: @Composable () -> Unit, headline: List<Phrase>, leave: () -> Unit, page: @Composable () -> Unit) {
    val pit = LocalPit.current
    val floor = pit.floor
    // Asked through the journal, which says when someone signs in or out.
    val isOpen = pit.sync.let { floor.service?.isOpen == true }
    var isSigningIn by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(isOpen) {
        if (isOpen) isSigningIn = false
        floor.enter()
    }
    Box(Modifier.fillMaxSize()) {
        val me = floor.me
        when {
            !isOpen && isSigningIn -> SignInView { isSigningIn = false }
            !isOpen -> Door(top, headline) { isSigningIn = true }
            me == null -> Waiting(top)
            me.signed < Floor.RULES -> RulesPage(leave)
            else -> Over(page)
        }
        Trouble()
    }
}

/** What everyone signs once before they can read or write. */
@Composable
private fun RulesPage(leave: () -> Unit) {
    val pit = LocalPit.current
    val rules =
        listOf(
            app("On the Floor I talk about"),
            mine("the trade, not the trader."),
            app("No threats, no hate, no harassment, nothing sexual, no selling."),
            app("If I do it anyway,"),
            mine("it comes down and I’m out."),
        )
    val sign = { pit.work { pit.floor.sign() } }
    HoldPage(rules, 76f, "Hold to sign", "Sign", "Can’t hold? Tap here to sign", sign) {
        TopBar("The Floor") { Small("Cancel", onClick = leave) }
    }
}

/** Before signing in. */
@Composable
private fun Door(top: @Composable () -> Unit, headline: List<Phrase>, signIn: () -> Unit) =
    Screen(top, { Button("Sign in", onClick = signIn) }) {
        val name = LocalPlatform.current.appName
        val needs = "It needs my $name account, the same one as the website. My journal works without it."
        val copy = "Signing in also keeps a copy of my journal in that account."
        Scrolling(22) {
            Words(headline, 50)
            Words(listOf(app(needs)), 22)
            Words(listOf(app(copy), mine("Nobody on the Floor sees a trade until I share it.")), 22)
        }
    }

@Composable
private fun Waiting(top: @Composable () -> Unit) {
    val pit = LocalPit.current
    Screen(top) {
        Ground {
            if (pit.floor.away)
                Block {
                    val edges = Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp)
                    Words(listOf(mine("I can’t reach the Floor."), app("My journal still works.")), 18, edges)
                    Foot("Try again") { pit.work { pit.floor.enter() } }
                }
        }
    }
}
