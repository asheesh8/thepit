package com.asheesh8.tradejournal.rules

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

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
