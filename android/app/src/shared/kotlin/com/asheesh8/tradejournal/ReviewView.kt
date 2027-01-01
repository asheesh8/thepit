package com.asheesh8.tradejournal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.rules.Closing
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.Pattern
import com.asheesh8.tradejournal.rules.Phrase
import com.asheesh8.tradejournal.rules.TradingDay
import com.asheesh8.tradejournal.rules.WeekNote
import com.asheesh8.tradejournal.rules.app
import com.asheesh8.tradejournal.rules.blank
import com.asheesh8.tradejournal.rules.dollars
import com.asheesh8.tradejournal.rules.mine
import com.asheesh8.tradejournal.rules.of
import kotlinx.serialization.Serializable

private fun Pit.closings(week: List<TradingDay>): List<Closing> = week.mapNotNull { ledger.closing(it) }

/** This week, or last week while this one is still empty. */
private fun Pit.latestWeek(): List<TradingDay> {
    val week = day.week
    val last = week[0].previous.week
    fun any(days: List<TradingDay>) = days.any { ledger.closing(it) != null || checkIn(it) != null }
    return if (!any(week) && any(last)) last else week
}

/** A finished week with no note yet. */
private fun Pit.unfinishedWeek(): TradingDay? {
    val week = day.week
    val done = if (ledger.closing(week[4]) != null) week else week[0].previous.week
    return done[0].takeIf { first -> closings(done).isNotEmpty() && ledger.book.weeks.none { it.week == first } }
}

/** The week in limits kept. Profit isn't on this page. */
@Composable
fun ReviewView() {
    val pit = LocalPit.current
    val book = pit.ledger.book
    val week = pit.earlier?.week ?: pit.latestWeek()
    val closings = pit.closings(week)
    val before = book.closings.any { it.day < week[0] }
    val streak = Pattern.streak(pit.store.signed, book.closings, pit.day)
    val mistakes = Pattern.mistakes(book.trades)
    val habit = habit(pit, week)
    Screen({ TopBar("${week[0].short} to ${week[4].short}") { Small("Settings") { pit.page = Page.Settings } } }, {
        val open = pit.unclosed
        if (open != null) Shout("Close ${open.name}", 44) { pit.page = Page.Close(open) }
        else if (book.closings.isEmpty()) Plain("Learn to journal") { pit.page = Page.Learn }
        if (open != null || book.closings.isEmpty()) Rule(faint = true)
    }) {
        // The red days reach both edges, so the margins belong to each part and not to the page.
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 24.dp), Arrangement.spacedBy(20.dp)) {
            Words(
                if (closings.isEmpty()) listOf(app("I haven’t"), mine("closed a day"), app(if (pit.earlier == null) "this week." else "that week."))
                else listOf(app("I kept my limits on"), mine("${closings.count { it.keptLimits }} of ${closings.size.of("day")}.")), 62, Modifier.page(20.dp),
            )
            Column {
                for (day in week) DayRow(pit, day)
                Column(Modifier.page(20.dp)) {
                    Rule()
                    Ends {
                        if (before) Plain("Week before") { pit.earlier = week[0].previous.week[0] } else Box(Modifier)
                        if (pit.earlier != null) Plain("Back to now", align = Alignment.CenterEnd) { pit.earlier = null }
                    }
                }
            }
            Column(Modifier.page(20.dp), Arrangement.spacedBy(20.dp)) {
                if (habit != null) Words(habit, 27)
                if (streak > 1) Words(listOf(app("I’ve opened and closed"), mine("$streak days in a row.")), 27)
                for (found in mistakes) Words(listOf(app("When I ${found.tag.label}, I lost"), mine("${found.lost} of ${found.all}."), app("On my other trades,"), mine("${found.otherLost} of ${found.otherAll}.")), 27)
                // Straight after the week's own last line, a second line would only double it.
                Patterns(pit, line = habit != null || mistakes.isNotEmpty() || streak > 1 || pit.earlier != null || before)
                pit.unfinishedWeek()?.let { unfinished ->
                    Tap({ pit.page = Page.Week(unfinished) }, Modifier.fillMaxWidth().heightIn(min = 58.dp).background(Look.on), align = Alignment.Center) { Ink(Look.onInk) { OneLine("Finish the week", 21.dp.fixed, tracking = 0f) } }
                }
            }
        }
    }
}

@Composable
private fun DayRow(pit: Pit, day: TradingDay) {
    val closing = pit.ledger.closing(day)
    val morning = pit.checkIn(day)
    val text = when {
        closing != null -> if (closing.traded) closing.outcome?.label ?: "" else "didn’t need a trade"
        day > pit.day -> ""
        day == pit.day -> "still open"
        else -> if (morning == null) "nothing written" else "never closed it"
    }
    val broke = closing != null && !closing.keptLimits
    val said = if (broke) morning?.stop?.let { "That morning I said I’d stop at ${it.label}." } else null
    // The day a limit broke is the one to look at, so it is the marked one, edge to edge.
    On(if (broke) Look.onBroke else Look.onPaper) {
        Tap({ pit.page = Page.Day(day) }, Modifier.fillMaxWidth().background(LocalSurface.current.back), says = "${day.name}, ${text.ifEmpty { "not yet" }}${if (said == null) "" else ". $said"}", enabled = closing != null || morning != null) {
            Column(Modifier.page(20.dp)) {
                Rule(modifier = Modifier.alpha(if (broke) 0f else 1f))
                Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                    Label(day.shortName, 18, Modifier.widthIn(min = 46.dp))
                    Ink(if (broke) LocalSurface.current.mark else LocalInk.current) { OneLine(text, 31.dp.fixed, weight = if (closing != null) Bold else Regular, tracking = -0.032f) }
                }
                if (said != null) Label(said, 17, Modifier.padding(bottom = 12.dp))
            }
        }
    }
}

/** What they said about the habit they chose, counted and not scored. */
private fun habit(pit: Pit, week: List<TradingDay>): List<Phrase>? {
    val answers = week.mapNotNull { pit.checkIn(it) }.filter { it.habitAnswer != null }
    val name = answers.lastOrNull()?.habit?.title?.lowercase() ?: return null
    val went = answers.count { it.habitAnswer == HabitAnswer.done }
    val later = answers.count { it.habitAnswer == HabitAnswer.later }
    return when {
        went + later == 0 -> null
        went == 0 -> listOf(app("I planned $name for after trading on"), mine("${later.of("day")}."))
        later == 0 -> listOf(app("I got $name in before trading on"), mine("${went.of("day")}."))
        else -> listOf(app("I got $name in before trading on"), mine("${went.of("day")},"), app("and planned it for after on"), mine("$later."))
    }
}

@Composable
private fun Patterns(pit: Pit, line: Boolean) = Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
    val closings = pit.ledger.book.closings
    val days = Pattern.days(pit.store.signed, closings).size
    val found = Pattern.find(pit.store.signed, closings)
    if (line) Rule()
    Label("What my check-ins say", 16, Modifier.semantics { heading() })
    if (days < Pattern.checkInsNeeded) Words(listOf(app("Not enough yet. I start comparing after"), mine("${Pattern.checkInsNeeded} closed days."), app("I have"), mine("$days.")), 27)
    else if (found.isEmpty()) {
        val missing = Pattern.missing(pit.store.signed, closings)
        Words(if (missing != null) listOf(app("Nothing stands out yet."), mine(missing)) else listOf(app("Nothing stands out. Sleep, mood and arguments haven’t lined up with broken limits.")), 27)
    } else {
        found.take(3).forEachIndexed { i, pattern ->
            val size = if (i == 0) 44 else 29
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Words(listOf(app("${pattern.`when`} I broke my limits on"), mine("${pattern.broke} of ${pattern.days.of("day")}.")), size)
                Words(listOf(app(pattern.otherwise), mine("${pattern.otherBroke} of ${pattern.otherDays}.")), size)
            }
        }
        Pattern.late(pit.ledger.book.trades)?.let {
            Words(listOf(app("After 10:30 in New York I went off plan on"), mine("${it.off} of ${it.all.of("trade")}."), app("Before that,"), mine("${it.earlyOff} of ${it.earlyAll}.")), 29)
        }
        Label("From $days closed days. They’re worked out on this phone.", 15)
    }
}

@Serializable private data class Weekly(val answered: Boolean = false, val broke: Limits = Limits.kept, val change: String = "")

/** Once a week: the limit broken most, and one thing to change. */
@Composable
fun WeekView(week: TradingDay) {
    val pit = LocalPit.current
    var at by rememberDraft(Weekly.serializer()) { Weekly() }
    val cancel = { pit.page = Page.Tabs }
    if (!at.answered) {
        val closings = pit.closings(week.week)
        val options = Limits.entries.filter { it != Limits.kept }.map { kept -> kept to closings.count { it.traded && it.outcome == kept } }.sortedByDescending { it.second }
        Asking("Week of ${week.short}", listOf(app("This week I mostly"), blank), 76, cancel) {
            Tray("What did you do most?") {
                if (closings.all { it.keptLimits }) Answer("kept my limits", 34, 58) { at = at.copy(answered = true, broke = Limits.kept) }
                for ((kept, days) in options) Answer(kept.label + if (days > 0) ", ${days.of("day")}" else "", 32, 56) { at = at.copy(answered = true, broke = kept) }
            }
        }
        return
    }
    fun save() {
        val text = at.change.trim()
        if (text.isEmpty()) return
        pit.ledger.change { book -> book.copy(weeks = book.weeks.filter { it.week != week } + WeekNote(week, at.broke.takeIf { it != Limits.kept }, text)) }
        pit.show(Tab.review)
    }
    // Fees against payouts this month, if any were written down.
    val items = pit.ledger.book.money.filter { it.day.year == pit.day.year && it.day.month == pit.day.month }
    fun total(kind: MoneyKind) = items.filter { it.kind == kind }.sumOf { it.amount }
    val fees = total(MoneyKind.fee)
    val money = if (fees == 0) emptyList() else listOf(app("This month I paid"), mine(fees.dollars), app("in fees and was paid"), mine("${total(MoneyKind.payout).dollars}."))
    Asking("", listOf(app("This week I mostly"), mine("${at.broke.label}.")) + money + app("Next week I change one thing:") + (if (at.change.isEmpty()) blank else mine(at.change)), 48, cancel, { at = at.copy(answered = false) }) {
        Tray("One thing, small enough to do every day.") {
            Line("The one change", at.change, done = ::save) { at = at.copy(change = it) }
            Main("Keep it", Modifier.padding(vertical = 12.dp), at.change.isNotBlank(), ::save)
        }
    }
}
