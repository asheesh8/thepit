package com.asheesh8.tradejournal.rules

import kotlinx.serialization.Serializable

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
