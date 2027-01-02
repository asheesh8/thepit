package com.asheesh8.tradejournal.pitboss

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.Pit
import com.asheesh8.tradejournal.data.pitboss.BossSubject
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.data.pitboss.PitBossWords
import com.asheesh8.tradejournal.log.what
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.playbook.LeaveMissingPage
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.signedDollars
import com.asheesh8.tradejournal.rules.spoken
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.Button
import com.asheesh8.tradejournal.shared.Gap
import com.asheesh8.tradejournal.shared.LocalPlatform
import com.asheesh8.tradejournal.shared.Said
import com.asheesh8.tradejournal.shared.Symbol
import com.asheesh8.tradejournal.shared.Words

/** Opens Pit Boss from a trade or a closed day. It isn't there at all until the app has a server to ask. */
@Composable
fun BossButton(subject: BossSubject) {
    val pit = LocalPit.current
    if (!pit.canAskBoss(subject)) return
    val label = if (pit.boss.findCritique(subject) == null) "Ask Pit Boss" else "What Pit Boss said"
    Button(label, symbol = Symbol.PitBoss) { pit.open(Page.Boss(subject)) }
    Gap(4)
}

private fun Pit.canAskBoss(subject: BossSubject): Boolean {
    if (sync.server == null) return false
    return subject !is BossSubject.OneDay || ledger.closing(subject.day) != null
}

/** First where the words go, once. Then the words that would go, then what came back. */
@Composable
fun BossView(subject: BossSubject) {
    val pit = LocalPit.current
    val platform = LocalPlatform.current
    val words = PitBossWords(pit.ledger, pit::checkIn, platform::time).write(subject)
    /** The trader wants a new answer, because the trade or day changed. */
    var isAskingAgain by rememberSaveable { mutableStateOf(false) }
    /** The answer came in while this page was open. */
    var hasNewAnswer by remember { mutableStateOf(false) }
    val critique = pit.boss.findCritique(subject)
    when {
        critique != null && !isAskingAgain ->
            BossReply(subject, critique, hasNewAnswer, words.spoken != critique.words) {
                isAskingAgain = true
            }
        // The trade was deleted, so there is nothing to ask about.
        words.isEmpty() -> LeaveMissingPage()
        !pit.sync.isOn -> SignInFirst()
        !pit.boss.hasAgreed -> AgreeFirst()
        else ->
            SendWords(subject, words) {
                hasNewAnswer = true
                isAskingAgain = false
            }
    }
}

@Composable
private fun SignInFirst() {
    val pit = LocalPit.current
    val appName = LocalPlatform.current.appName
    BossPage(
        "Pit Boss needs my $appName account.",
        panel = {
            Button("Sign in") { pit.open(Page.ThePitAccount) }
            Gap(4)
        },
    ) {
        Block {
            Said(
                "It answers on $appName’s server, so I sign in first. " +
                    "Signing in also keeps a copy of my journal there."
            )
        }
    }
}

/** Agreeing sends nothing yet: the words come next. */
@Composable
private fun AgreeFirst() {
    val pit = LocalPit.current
    BossPage(
        "Pit Boss is an AI. It tells me straight.",
        panel = {
            Button("I agree, show me the words", onClick = pit.boss::agree)
            Gap(4)
        },
    ) {
        BossTerms()
    }
}

@Composable
private fun SendWords(subject: BossSubject, words: List<Phrase>, answered: () -> Unit) {
    val pit = LocalPit.current
    val feel = LocalHapticFeedback.current
    var trouble by remember { mutableStateOf<PitBoss.Trouble?>(null) }
    val isReading = pit.boss.subjectBeingRead == subject
    val isDone = trouble == PitBoss.Trouble.DoneForToday
    val label = if (isReading) "Reading it" else if (isDone) "Done for today" else "Send these words"
    fun send() {
        trouble = null
        // What is on the page now, even if it changes while the answer is on its way.
        val sentWords = words.spoken
        pit.work {
            trouble = pit.boss.ask(subject, sentWords)
            val isAnswerHere = pit.boss.findCritique(subject)?.words == sentWords
            if (trouble == null && isAnswerHere) {
                feel.performHapticFeedback(HapticFeedbackType.LongPress)
                answered()
            }
        }
    }
    BossPage(
        "This is everything it gets",
        note = pit.nameForBoss(subject),
        panel = {
            Button(label, enabled = pit.boss.subjectBeingRead == null && !isDone, onClick = { send() })
            Gap(4)
        },
    ) {
        trouble?.let { Block(marked = true) { Said(explain(it)) } }
        Block { Words(words, 20, Modifier.padding(14.dp)) }
    }
}

/** "Pit Boss on −$100, short MNQ" */
private fun Pit.nameForBoss(subject: BossSubject): String =
    when (subject) {
        is BossSubject.OneDay -> "Pit Boss on ${subject.day.name}, ${subject.day.short}"
        is BossSubject.OneTrade -> {
            val trade = ledger.book.trades.firstOrNull { it.id == subject.id }
            if (trade == null) "Pit Boss" else "Pit Boss on ${trade.result.signedDollars}, ${trade.what}"
        }
    }

private fun explain(trouble: PitBoss.Trouble) =
    when (trouble) {
        PitBoss.Trouble.SignedOut -> "I’m signed out, so nothing was read."
        PitBoss.Trouble.Offline -> "No answer came back. I can try again when there’s a connection."
        PitBoss.Trouble.DoneForToday -> "Pit Boss is done for today. I can ask again tomorrow."
        PitBoss.Trouble.CannotAnswer -> "Pit Boss can’t answer right now. I can try again later."
    }
