package com.asheesh8.tradejournal.rules

import kotlinx.serialization.Serializable

/** A run of words. Thin words are the app's, bold words are the trader's answers. */
@Serializable
data class Phrase(
    val text: String,
    val answers: Step? = null,
    val isBlank: Boolean = false,
    val startsParagraph: Boolean = false,
    val bold: Boolean = answers != null,
    /** Said in red. */
    val warns: Boolean = false,
)

fun app(text: String) = Phrase(text)

fun answer(text: String, step: Step) = Phrase(text, step)

/** Bold words that aren't a check-in answer, so they can't be tapped to change one. */
fun mine(text: String) = Phrase(text, bold = true)

/** Said in red when it wasn't, as that is the thing to notice. */
fun plan(kept: Boolean, starts: Boolean = false) =
    Phrase(
        (if (kept) "in my plan." else "not in my plan.").let {
            if (starts) it.replaceFirstChar(Char::uppercase) else it
        },
        bold = true,
        warns = !kept,
    )

val blank = Phrase("", isBlank = true)

private const val GLUE = "\u00A0"

/** Plain words, for TalkBack and for tests. */
val List<Phrase>.spoken: String
    get() = joinToString(" ") { if (it.isBlank) "blank" else it.text }.replace(GLUE, " ")

/**
 * The sentence so far. [open] is the question being asked, shown as a blank. With [paragraphs] it reads as three: me,
 * my plan, my limits.
 */
fun CheckIn.sentence(open: Step? = null, paragraphs: Boolean = false): List<Phrase> = steps.flatMap { step ->
    if (step == open) return@flatMap prompt(step) + blank
    // The level is part of the setup's words, so an open level replaces them.
    if (step == Step.Setup && open == Step.Level) return@flatMap emptyList()
    if (!isAnswered(step) && !needsReply(step)) return@flatMap emptyList()
    val phrases = words(step)
    if (paragraphs && (step == Step.Room || step == Step.Setup) && phrases.isNotEmpty())
        listOf(phrases[0].copy(startsParagraph = true)) + phrases.drop(1)
    else phrases
}

val CheckIn.plainText
    get() = sentence().spoken

private fun CheckIn.prompt(step: Step): List<Phrase> =
    when (step) {
        Step.Sleep -> listOf(app("I slept"))
        Step.Mood,
        Step.Body -> listOf(app("I’m"))
        Step.Push,
        Step.Argument,
        Step.Habit,
        Step.Room -> emptyList()
        Step.Stop -> listOf(app("I stop at"))
        Step.Setup -> listOf(app("I’m waiting for"))
        Step.Level -> listOf(app("I’m waiting for"), answer(setup?.levelPrefix ?: "", Step.Setup))
        Step.Promise -> listOf(app("If I lose two in a row,"))
    }

fun CheckIn.words(step: Step): List<Phrase> =
    when (step) {
        Step.Sleep -> listOf(app("I slept"), answer("${sleep!!.label.replace(" to ", "${GLUE}to$GLUE")}.", step))
        Step.Mood -> listOf(app("I’m"), answer("${mood!!.label}.", step))
        Step.Push ->
            when (push!!) {
                Push.Nothing -> listOf(answer("Nothing", step), app("is pushing me."))
                Push.Loss -> listOf(app("I want to"), answer("make back a loss.", step))
                Push.Money -> listOf(app("I need"), answer("the money.", step))
                Push.Bored -> listOf(app("I’m"), answer("bored.", step))
                Push.MissingOut -> listOf(app("I’m"), answer("scared of missing out.", step))
            }
        Step.Argument ->
            when (argument!!) {
                Argument.No -> listOf(app("I argued with"), answer("no one.", step))
                Argument.MadeRight -> listOf(app("I argued with someone and"), answer("made it right.", step))
                Argument.NotRight -> listOf(app("I argued with someone and"), answer("it’s not right yet.", step))
            }
        Step.Body -> listOf(app("I’m"), answer("${body!!.label}.", step))
        Step.Habit -> habit!!.words(habitAnswer!!)
        Step.Room -> listOf(app("${account!!.name} has"), answer("${account.room.dollars}${GLUE}left.", step))
        Step.Stop ->
            listOf(
                app("I stop at"),
                answer("${stop!!.label.replace("${stop.trades} tr", "${stop.trades}${GLUE}tr")}.", step),
            )
        Step.Setup -> {
            val setup = setup!!
            when {
                setup == Setup.None -> listOf(app("I’m"), answer("not trading today.", step))
                // A strategy has its own words for the entry.
                setup == Setup.Own -> listOf(app("I’m waiting for"), answer(ownName.ended, step))
                setup.needsLevel ->
                    if (level == null) emptyList() else listOf(app("I’m waiting for"), answer(setup.levelPrefix, step))
                else -> listOf(app("I’m waiting for"), answer("${setup.label},", step), app("then a"), entry)
            }
        }
        Step.Level -> listOf(answer("${level!!.label},", step), app("then a"), entry)
        Step.Promise ->
            listOf(app("If I lose two in a row, I"), answer("${promise!!.words.replace("15 ", "15$GLUE")}.", step))
    }

private val CheckIn.entry
    get() = answer("$entryMinutes-minute entry.", if (setup!!.needsLevel) Step.Level else Step.Setup)

private val CheckIn.ownName
    get() = own?.name ?: Setup.Own.label

/** "a sweep of Asia high", "a 4-hour gap", "London sweep" */
val CheckIn.waitingFor: String?
    get() =
        when {
            setup == null || setup == Setup.None -> null
            setup == Setup.Own -> ownName
            setup.needsLevel -> "${setup.levelPrefix} ${level?.label ?: "a level"}"
            else -> setup.label
        }

val CheckIn.plan: List<Phrase>
    get() {
        val setupWords = waitingFor ?: return listOf(app("I planned"), mine("no trade today."))
        if (setup == Setup.Own) return listOf(app("I’m waiting for"), mine(setupWords.ended))
        return listOf(app("I’m waiting for"), mine("$setupWords,"), app("then a"), mine("$entryMinutes-minute entry."))
    }

/** What was signed, as a name and an answer on each line: the part of it that the day is held to. */
val CheckIn.promised: List<Pair<String, String>>
    get() = buildList {
        addAll(waiting)
        stop?.let { add("Stop" to it.label) }
        promise?.let { add("Two losses" to if (it == Promise.WalkAway) "walk away, 15 minutes" else it.words) }
    }
private val CheckIn.waiting: List<Pair<String, String>>
    get() {
        val line = "Wait for" to (waitingFor ?: "no trade today")
        // A strategy says for itself when to get in.
        val hasEntry = waitingFor != null && setup != Setup.Own
        return if (hasEntry) listOf(line, "Get in" to "off the $entryMinutes-minute") else listOf(line)
    }

/** All of it. How they slept and felt is only ever shown to them. */
val CheckIn.answers: List<Pair<String, String>>
    get() = buildList {
        sleep?.let { add("Slept" to it.label) }
        mood?.let { add("I feel" to it.label) }
        push?.let {
            add(
                "Pushing me" to
                    when (it) {
                        Push.Nothing -> "nothing"
                        Push.Loss -> "making back a loss"
                        Push.Money -> "needing the money"
                        Push.Bored -> "being bored"
                        Push.MissingOut -> "fear of missing out"
                    }
            )
        }
        argument?.let {
            add(
                "Argued" to
                    when (it) {
                        Argument.No -> "with no one"
                        Argument.MadeRight -> "and made it right"
                        Argument.NotRight -> "and it’s not right yet"
                    }
            )
        }
        body?.let { add("Body" to it.label) }
        habitAnswer?.let {
            add(
                (habit?.title ?: "Habit") to
                    when (it) {
                        HabitAnswer.Done -> "already went"
                        HabitAnswer.Later -> "going after"
                        HabitAnswer.NotToday -> "not today"
                    }
            )
        }
        addAll(waiting)
        account?.let { add("Room left" to "${it.room.dollars}, ${it.name}") }
        addAll(promised.filter { it.first == "Stop" || it.first == "Two losses" })
    }

/** The morning in the past tense, short enough to read beside what happened. */
val CheckIn.said: List<Phrase>
    get() = buildList {
        if (sleep != null && mood != null)
            addAll(listOf(app("I’d slept"), mine(sleep.label), app("and was"), mine("${mood.label}.")))
        val setup = waitingFor
        if (setup == null) {
            add(app("I said I"))
            add(mine("wouldn’t trade."))
            return@buildList
        }
        add(app("I’d wait for"))
        add(mine(setup.ended))
        stop?.let {
            add(app("I’d stop at"))
            add(mine("${it.label}."))
        }
        promise?.let {
            add(app("If I lost two in a row, I’d"))
            add(mine("${it.words}."))
        }
    }

/** The same words without their period, to carry on in a sentence. */
val String.unended
    get() = removeSuffix(".")
/** Words a trader typed, closed with a period if they left it off. */
val String.ended
    get() = if (isEmpty() || last() in ".!?") this else "$this."
/** Numbers stay on the line with what they count: "4 trades", "1 of 20". */
val String.glued
    get() = replace(Regex("(\\d) (?=[a-z])"), "$1$GLUE").replace(Regex("(\\d${GLUE}of) (?=\\d)"), "$1$GLUE")
