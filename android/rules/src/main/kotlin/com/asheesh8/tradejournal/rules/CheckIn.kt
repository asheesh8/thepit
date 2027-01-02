package com.asheesh8.tradejournal.rules

import kotlinx.serialization.Serializable

@Serializable
enum class Sleep(val label: String) {
    under5("under 5 hours"),
    fiveToSix("5 to 6 hours"),
    sixToSeven("6 to 7 hours"),
    sevenPlus("7 hours or more");

    val isShort
        get() = this == under5 || this == fiveToSix
}

@Serializable
enum class Mood {
    calm,
    sharp,
    tired,
    anxious,
    angry,
    hyped,
}

@Serializable
enum class Push(val label: String) {
    nothing("Nothing is pushing me"),
    loss("I want to make back a loss"),
    money("I need the money"),
    bored("I’m bored"),
    missingOut("I’m scared of missing out"),
}

@Serializable
enum class Argument(val label: String) {
    no("No"),
    madeRight("Yes, and we made it right"),
    notRight("Yes, and it’s not right yet"),
}

@Serializable
enum class Body(val label: String) {
    fine("sober and well"),
    drinking("hungover or drinking"),
    high("high"),
    sick("sick"),
}

@Serializable
data class Stop(val loss: Int, val trades: Int) {
    val label: String
        get() = "${loss.dollars} or ${trades.of("trade")}"
}

/** [own] is one of the trader's strategies, named in the check-in's own [Own]. */
@Serializable
enum class Setup(val label: String) {
    sweep("a liquidity sweep"),
    failedGap("a fair value gap that fails"),
    fourHourGap("a 4-hour gap"),
    openingRange("an opening range break"),
    failedBreakout("a failed breakout"),
    own("my own setup"),
    none("nothing, no trade today");

    /** The setups that happen at a session high or low. */
    val needsLevel
        get() = this == sweep || this == failedBreakout

    val levelPrefix
        get() = if (this == sweep) "a sweep of" else "a failed breakout at"

    companion object {
        val builtIn = listOf(sweep, failedGap, fourHourGap, openingRange, failedBreakout)
    }
}

/** A strategy as it was called that morning, so an old day reads the same after it is renamed or removed. */
@Serializable data class Own(val id: String, val name: String)

@Serializable
enum class Level(val label: String) {
    asiaHigh("Asia high"),
    asiaLow("Asia low"),
    londonHigh("London high"),
    londonLow("London low"),
    newYorkHigh("New York high"),
    newYorkLow("New York low"),
}

@Serializable
enum class Promise(val words: String) {
    walkAway("walk away for 15 minutes"),
    stopForDay("stop for the day"),
    oneMicro("drop to one micro");

    val label
        get() = "I $words"
}

/**
 * One thing outside trading that a trader can choose to be asked about. Off unless they turn it on, and never more than
 * one.
 */
@Serializable
enum class Habit(val title: String, val question: String, private val place: String) {
    gym("The gym", "Is the gym in your day?", "to the gym"),
    walk("A walk", "Is a walk in your day?", "for a walk"),
    run("A run", "Is a run in your day?", "for a run");

    internal fun words(answer: HabitAnswer) =
        when (answer) {
            HabitAnswer.done -> listOf(app("I already"), answer("went $place.", Step.habit))
            HabitAnswer.later -> listOf(app("I’m going $place"), answer("after I trade.", Step.habit))
            HabitAnswer.notToday -> listOf(app("I’m"), answer("not going $place today.", Step.habit))
        }
}

@Serializable
enum class HabitAnswer(val label: String) {
    done("I already went"),
    later("I’m going after"),
    notToday("Not today"),
}

@Serializable
enum class Step(val title: String) {
    sleep("Sleep"),
    mood("State"),
    push("What’s pushing me"),
    argument("Argument"),
    body("Sober and well"),
    habit("Habit"),
    setup("Setup"),
    level("Level"),
    room("Room left"),
    stop("My stop"),
    promise("After two losses"),
}

@Serializable
data class Account(
    val name: String,
    /** Dollars left before the account fails. */
    val room: Int,
)

/** One trader's check-in for one trading day. Every answer starts empty. */
@Serializable
data class CheckIn(
    val day: TradingDay,
    val sleep: Sleep? = null,
    val mood: Mood? = null,
    val push: Push? = null,
    val argument: Argument? = null,
    /** The trader has read "Make it right before you trade" and chosen to keep going. */
    val keptGoing: Boolean = false,
    /** The same, after the reply to wanting to make back a loss. */
    val keptGoingAfterLoss: Boolean? = null,
    val body: Body? = null,
    /** They read "Sit this one out" and chose to trade anyway. */
    val keptGoingAfterBody: Boolean? = null,
    /** The habit they chose to be asked about, if any. */
    val habit: Habit? = null,
    val habitAnswer: HabitAnswer? = null,
    val account: Account? = null,
    val stop: Stop? = null,
    val setup: Setup? = null,
    val level: Level? = null,
    val own: Own? = null,
    val entryMinutes: Int = 5,
    val promise: Promise? = null,
    @Serializable(Time::class) val signedAt: java.time.Instant? = null,
) {
    val notTrading
        get() = setup == Setup.none

    /**
     * Questions that apply, given the answers so far. The setup comes before the money, so a day with no trade ends
     * there.
     */
    val steps: List<Step>
        get() =
            Step.entries.filter {
                when (it) {
                    Step.habit -> habit != null
                    Step.level -> setup?.needsLevel ?: false
                    Step.room,
                    Step.stop -> !notTrading
                    // With one trade allowed there is no losing two in a row.
                    Step.promise -> !notTrading && stop?.trades != 1
                    else -> true
                }
            }

    fun isAnswered(step: Step) =
        when (step) {
            Step.sleep -> sleep != null
            Step.mood -> mood != null
            Step.push -> push != null && !needsReply(Step.push)
            Step.argument -> argument != null && !needsReply(Step.argument)
            Step.body -> body != null && !needsReply(Step.body)
            Step.habit -> habitAnswer != null
            Step.room -> account != null
            Step.stop -> stop != null
            Step.setup -> setup != null
            Step.level -> level != null
            Step.promise -> promise != null
        }

    /** The app has something to say about this answer, and the trader hasn't chosen to keep going yet. */
    fun needsReply(step: Step) =
        when (step) {
            Step.push -> push == Push.loss && keptGoingAfterLoss != true
            Step.argument -> argument == Argument.notRight && !keptGoing
            Step.body -> body != null && body != Body.fine && keptGoingAfterBody != true
            else -> false
        }

    val nextStep: Step?
        get() = steps.firstOrNull { !isAnswered(it) }

    fun answer(value: Push) = copy(push = value, keptGoingAfterLoss = null)

    fun answer(value: Argument) = copy(argument = value, keptGoing = false)

    fun answer(value: Body) = copy(body = value, keptGoingAfterBody = null)

    /** They read "Sit this one out" and agreed. */
    fun sitOut() = copy(keptGoingAfterBody = true).answer(Setup.none)

    /** Changing the account can leave less room than the stop allows, so the stop is asked again. */
    fun answer(value: Account) = copy(account = value, stop = stop?.takeIf { it.loss <= value.room })

    fun answer(value: Setup) = copy(setup = value, level = if (value != setup) null else level, own = null)

    fun answer(value: Own) = answer(Setup.own).copy(own = value)

    companion object {
        /** How long a walk lasts. The promise says the same in words. */
        const val walkMinutes = 15L
    }
}

// The sentence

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
    if (step == Step.setup && open == Step.level) return@flatMap emptyList()
    if (!isAnswered(step) && !needsReply(step)) return@flatMap emptyList()
    val phrases = words(step)
    if (paragraphs && (step == Step.room || step == Step.setup) && phrases.isNotEmpty())
        listOf(phrases[0].copy(startsParagraph = true)) + phrases.drop(1)
    else phrases
}

val CheckIn.plainText
    get() = sentence().spoken

private fun CheckIn.prompt(step: Step): List<Phrase> =
    when (step) {
        Step.sleep -> listOf(app("I slept"))
        Step.mood,
        Step.body -> listOf(app("I’m"))
        Step.push,
        Step.argument,
        Step.habit,
        Step.room -> emptyList()
        Step.stop -> listOf(app("I stop at"))
        Step.setup -> listOf(app("I’m waiting for"))
        Step.level -> listOf(app("I’m waiting for"), answer(setup?.levelPrefix ?: "", Step.setup))
        Step.promise -> listOf(app("If I lose two in a row,"))
    }

private fun CheckIn.words(step: Step): List<Phrase> =
    when (step) {
        Step.sleep -> listOf(app("I slept"), answer("${sleep!!.label.replace(" to ", "${GLUE}to$GLUE")}.", step))
        Step.mood -> listOf(app("I’m"), answer("${mood!!.name}.", step))
        Step.push ->
            when (push!!) {
                Push.nothing -> listOf(answer("Nothing", step), app("is pushing me."))
                Push.loss -> listOf(app("I want to"), answer("make back a loss.", step))
                Push.money -> listOf(app("I need"), answer("the money.", step))
                Push.bored -> listOf(app("I’m"), answer("bored.", step))
                Push.missingOut -> listOf(app("I’m"), answer("scared of missing out.", step))
            }
        Step.argument ->
            when (argument!!) {
                Argument.no -> listOf(app("I argued with"), answer("no one.", step))
                Argument.madeRight -> listOf(app("I argued with someone and"), answer("made it right.", step))
                Argument.notRight -> listOf(app("I argued with someone and"), answer("it’s not right yet.", step))
            }
        Step.body -> listOf(app("I’m"), answer("${body!!.label}.", step))
        Step.habit -> habit!!.words(habitAnswer!!)
        Step.room -> listOf(app("${account!!.name} has"), answer("${account.room.dollars}${GLUE}left.", step))
        Step.stop ->
            listOf(
                app("I stop at"),
                answer("${stop!!.label.replace("${stop.trades} tr", "${stop.trades}${GLUE}tr")}.", step),
            )
        Step.setup -> {
            val setup = setup!!
            when {
                setup == Setup.none -> listOf(app("I’m"), answer("not trading today.", step))
                // A strategy has its own words for the entry.
                setup == Setup.own -> listOf(app("I’m waiting for"), answer(ownName.ended, step))
                setup.needsLevel ->
                    if (level == null) emptyList() else listOf(app("I’m waiting for"), answer(setup.levelPrefix, step))
                else -> listOf(app("I’m waiting for"), answer("${setup.label},", step), app("then a"), entry)
            }
        }
        Step.level -> listOf(answer("${level!!.label},", step), app("then a"), entry)
        Step.promise ->
            listOf(app("If I lose two in a row, I"), answer("${promise!!.words.replace("15 ", "15$GLUE")}.", step))
    }

private val CheckIn.entry
    get() = answer("$entryMinutes-minute entry.", if (setup!!.needsLevel) Step.level else Step.setup)

private val CheckIn.ownName
    get() = own?.name ?: Setup.own.label

/** "a sweep of Asia high", "a 4-hour gap", "London sweep" */
val CheckIn.waitingFor: String?
    get() =
        when {
            setup == null || setup == Setup.none -> null
            setup == Setup.own -> ownName
            setup.needsLevel -> "${setup.levelPrefix} ${level?.label ?: "a level"}"
            else -> setup.label
        }

val CheckIn.plan: List<Phrase>
    get() {
        val setupWords = waitingFor ?: return listOf(app("I planned"), mine("no trade today."))
        if (setup == Setup.own) return listOf(app("I’m waiting for"), mine(setupWords.ended))
        return listOf(app("I’m waiting for"), mine("$setupWords,"), app("then a"), mine("$entryMinutes-minute entry."))
    }

/** What was signed, as a name and an answer on each line: the part of it that the day is held to. */
val CheckIn.promised: List<Pair<String, String>>
    get() = buildList {
        addAll(waiting)
        stop?.let { add("Stop" to it.label) }
        promise?.let { add("Two losses" to if (it == Promise.walkAway) "walk away, 15 minutes" else it.words) }
    }
private val CheckIn.waiting: List<Pair<String, String>>
    get() {
        val line = "Wait for" to (waitingFor ?: "no trade today")
        // A strategy says for itself when to get in.
        val hasEntry = waitingFor != null && setup != Setup.own
        return if (hasEntry) listOf(line, "Get in" to "off the $entryMinutes-minute") else listOf(line)
    }

/** All of it. How they slept and felt is only ever shown to them. */
val CheckIn.answers: List<Pair<String, String>>
    get() = buildList {
        sleep?.let { add("Slept" to it.label) }
        mood?.let { add("I feel" to it.name) }
        push?.let {
            add(
                "Pushing me" to
                    when (it) {
                        Push.nothing -> "nothing"
                        Push.loss -> "making back a loss"
                        Push.money -> "needing the money"
                        Push.bored -> "being bored"
                        Push.missingOut -> "fear of missing out"
                    }
            )
        }
        argument?.let {
            add(
                "Argued" to
                    when (it) {
                        Argument.no -> "with no one"
                        Argument.madeRight -> "and made it right"
                        Argument.notRight -> "and it’s not right yet"
                    }
            )
        }
        body?.let { add("Body" to it.label) }
        habitAnswer?.let {
            add(
                (habit?.title ?: "Habit") to
                    when (it) {
                        HabitAnswer.done -> "already went"
                        HabitAnswer.later -> "going after"
                        HabitAnswer.notToday -> "not today"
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
            addAll(listOf(app("I’d slept"), mine(sleep.label), app("and was"), mine("${mood.name}.")))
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
