package com.asheesh8.tradejournal.rules

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
enum class Sleep(val label: String) {
    @SerialName("under5") Under5("under 5 hours"),
    @SerialName("fiveToSix") FiveToSix("5 to 6 hours"),
    @SerialName("sixToSeven") SixToSeven("6 to 7 hours"),
    @SerialName("sevenPlus") SevenPlus("7 hours or more");

    val isShort
        get() = this == Under5 || this == FiveToSix
}

@Serializable
enum class Mood(val label: String) {
    @SerialName("calm") Calm("calm"),
    @SerialName("sharp") Sharp("sharp"),
    @SerialName("tired") Tired("tired"),
    @SerialName("anxious") Anxious("anxious"),
    @SerialName("angry") Angry("angry"),
    @SerialName("hyped") Hyped("hyped"),
}

@Serializable
enum class Push(val label: String) {
    @SerialName("nothing") Nothing("Nothing is pushing me"),
    @SerialName("loss") Loss("I want to make back a loss"),
    @SerialName("money") Money("I need the money"),
    @SerialName("bored") Bored("I’m bored"),
    @SerialName("missingOut") MissingOut("I’m scared of missing out"),
}

@Serializable
enum class Argument(val label: String) {
    @SerialName("no") No("No"),
    @SerialName("madeRight") MadeRight("Yes, and we made it right"),
    @SerialName("notRight") NotRight("Yes, and it’s not right yet"),
}

@Serializable
enum class Body(val label: String) {
    @SerialName("fine") Fine("sober and well"),
    @SerialName("drinking") Drinking("hungover or drinking"),
    @SerialName("high") High("high"),
    @SerialName("sick") Sick("sick"),
}

@Serializable
data class Stop(val loss: Int, val trades: Int) {
    val label: String
        get() = "${loss.dollars} or ${trades.of("trade")}"
}

/** [own] is one of the trader's strategies, named in the check-in's own [Own]. */
@Serializable
enum class Setup(val label: String) {
    @SerialName("sweep") Sweep("a liquidity sweep"),
    @SerialName("failedGap") FailedGap("a fair value gap that fails"),
    @SerialName("fourHourGap") FourHourGap("a 4-hour gap"),
    @SerialName("openingRange") OpeningRange("an opening range break"),
    @SerialName("failedBreakout") FailedBreakout("a failed breakout"),
    @SerialName("own") Own("my own setup"),
    @SerialName("none") None("nothing, no trade today");

    /** The setups that happen at a session high or low. */
    val needsLevel
        get() = this == Sweep || this == FailedBreakout

    val levelPrefix
        get() = if (this == Sweep) "a sweep of" else "a failed breakout at"

    companion object {
        val builtIn = listOf(Sweep, FailedGap, FourHourGap, OpeningRange, FailedBreakout)
    }
}

/** A strategy as it was called that morning, so an old day reads the same after it is renamed or removed. */
@Serializable data class Own(val id: String, val name: String)

@Serializable
enum class Level(val label: String) {
    @SerialName("asiaHigh") AsiaHigh("Asia high"),
    @SerialName("asiaLow") AsiaLow("Asia low"),
    @SerialName("londonHigh") LondonHigh("London high"),
    @SerialName("londonLow") LondonLow("London low"),
    @SerialName("newYorkHigh") NewYorkHigh("New York high"),
    @SerialName("newYorkLow") NewYorkLow("New York low"),
}

@Serializable
enum class Promise(val words: String) {
    @SerialName("walkAway") WalkAway("walk away for 15 minutes"),
    @SerialName("stopForDay") StopForDay("stop for the day"),
    @SerialName("oneMicro") OneMicro("drop to one micro");

    val label
        get() = "I $words"
}

/**
 * One thing outside trading that a trader can choose to be asked about. Off unless they turn it on, and never more than
 * one.
 */
@Serializable
enum class Habit(val title: String, val question: String, private val place: String) {
    @SerialName("gym") Gym("The gym", "Is the gym in your day?", "to the gym"),
    @SerialName("walk") Walk("A walk", "Is a walk in your day?", "for a walk"),
    @SerialName("run") Run("A run", "Is a run in your day?", "for a run");

    internal fun words(answer: HabitAnswer) =
        when (answer) {
            HabitAnswer.Done -> listOf(app("I already"), answer("went $place.", Step.Habit))
            HabitAnswer.Later -> listOf(app("I’m going $place"), answer("after I trade.", Step.Habit))
            HabitAnswer.NotToday -> listOf(app("I’m"), answer("not going $place today.", Step.Habit))
        }
}

@Serializable
enum class HabitAnswer(val label: String) {
    @SerialName("done") Done("I already went"),
    @SerialName("later") Later("I’m going after"),
    @SerialName("notToday") NotToday("Not today"),
}

@Serializable
enum class Step(val title: String) {
    Sleep("Sleep"),
    Mood("State"),
    Push("What’s pushing me"),
    Argument("Argument"),
    Body("Sober and well"),
    Habit("Habit"),
    Setup("Setup"),
    Level("Level"),
    Room("Room left"),
    Stop("My stop"),
    Promise("After two losses"),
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
        get() = setup == Setup.None

    /**
     * Questions that apply, given the answers so far. The setup comes before the money, so a day with no trade ends
     * there.
     */
    val steps: List<Step>
        get() =
            Step.entries.filter {
                when (it) {
                    Step.Habit -> habit != null
                    Step.Level -> setup?.needsLevel ?: false
                    Step.Room,
                    Step.Stop -> !notTrading
                    // With one trade allowed there is no losing two in a row.
                    Step.Promise -> !notTrading && stop?.trades != 1
                    else -> true
                }
            }

    fun isAnswered(step: Step) =
        when (step) {
            Step.Sleep -> sleep != null
            Step.Mood -> mood != null
            Step.Push -> push != null && !needsReply(Step.Push)
            Step.Argument -> argument != null && !needsReply(Step.Argument)
            Step.Body -> body != null && !needsReply(Step.Body)
            Step.Habit -> habitAnswer != null
            Step.Room -> account != null
            Step.Stop -> stop != null
            Step.Setup -> setup != null
            Step.Level -> level != null
            Step.Promise -> promise != null
        }

    /** The app has something to say about this answer, and the trader hasn't chosen to keep going yet. */
    fun needsReply(step: Step) =
        when (step) {
            Step.Push -> push == Push.Loss && keptGoingAfterLoss != true
            Step.Argument -> argument == Argument.NotRight && !keptGoing
            Step.Body -> body != null && body != Body.Fine && keptGoingAfterBody != true
            else -> false
        }

    val nextStep: Step?
        get() = steps.firstOrNull { !isAnswered(it) }

    fun answer(value: Push) = copy(push = value, keptGoingAfterLoss = null)

    fun answer(value: Argument) = copy(argument = value, keptGoing = false)

    fun answer(value: Body) = copy(body = value, keptGoingAfterBody = null)

    /** They read "Sit this one out" and agreed. */
    fun sitOut() = copy(keptGoingAfterBody = true).answer(Setup.None)

    /** Changing the account can leave less room than the stop allows, so the stop is asked again. */
    fun answer(value: Account) = copy(account = value, stop = stop?.takeIf { it.loss <= value.room })

    fun answer(value: Setup) = copy(setup = value, level = if (value != setup) null else level, own = null)

    fun answer(value: Own) = answer(Setup.Own).copy(own = value)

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

private fun CheckIn.words(step: Step): List<Phrase> =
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
