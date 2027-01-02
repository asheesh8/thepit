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
