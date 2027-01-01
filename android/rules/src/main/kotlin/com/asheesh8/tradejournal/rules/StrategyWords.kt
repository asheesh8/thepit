package com.asheesh8.tradejournal.rules

/** How the line starts when it is read. */
val StrategyLine.start: String
    get() =
        when (this) {
            StrategyLine.Setup -> "I wait for"
            StrategyLine.Entry -> "I get in when"
            StrategyLine.Stop -> "My stop goes"
            StrategyLine.Target -> "I take profit at"
            StrategyLine.Risk -> "I risk"
            StrategyLine.Mistakes -> "I ruin it by"
            StrategyLine.Avoid -> "I leave it alone when"
            StrategyLine.Market -> "I trade it on"
            StrategyLine.Timeframes -> "I read it on"
            StrategyLine.Notes -> "I also know"
            StrategyLine.Mantra -> "I tell myself"
        }

val StrategyLine.question: String
    get() =
        when (this) {
            StrategyLine.Setup -> "What has to be there first?"
            StrategyLine.Entry -> "What exactly gets me in?"
            StrategyLine.Stop -> "Where am I wrong?"
            StrategyLine.Target -> "Where do I get paid?"
            StrategyLine.Risk -> "How much, and how many tries?"
            StrategyLine.Mistakes -> "How do I usually spoil this one?"
            StrategyLine.Avoid -> "When is it not worth taking?"
            StrategyLine.Market -> "Which markets?"
            StrategyLine.Timeframes -> "Which charts do I look at?"
            StrategyLine.Notes -> "Anything else worth keeping?"
            StrategyLine.Mantra -> "One line for when it gets hard."
        }

/** Ready words, so a line can be written with a thumb. They can be changed after. */
val StrategyLine.ideas: List<String>
    get() =
        when (this) {
            StrategyLine.Setup ->
                listOf(
                    "a sweep of Asia high",
                    "a fair value gap that fails",
                    "a 4-hour gap",
                    "an opening range break",
                    "a sweep of London low",
                )
            StrategyLine.Entry ->
                listOf(
                    "the 5-minute closes back inside",
                    "price comes back to the gap",
                    "the 5-minute breaks structure",
                )
            StrategyLine.Stop -> listOf("past the sweep", "behind the gap", "behind the last swing")
            StrategyLine.Target ->
                listOf("the other side of the range", "twice my risk", "the next session high or low")
            StrategyLine.Risk -> listOf("$100 a trade", "one micro", "$100, two tries a day")
            StrategyLine.Mistakes -> listOf("getting in before the sweep", "moving my stop", "chasing it")
            StrategyLine.Avoid ->
                listOf("there’s big news coming", "I missed the first move", "I already lost twice")
            StrategyLine.Market -> listOf("MNQ", "MES", "MGC", "NQ", "ES")
            StrategyLine.Timeframes -> listOf("the 4-hour, then the 5-minute", "the 15-minute, then the 1-minute")
            StrategyLine.Notes -> emptyList()
            StrategyLine.Mantra -> listOf("no sweep, no trade", "the next one owes me nothing")
        }

/**
 * One written line as it reads on a page: thin start, bold words. Text that is its own sentence, as most on the website
 * is, gets a colon in front.
 */
fun Strategy.read(line: StrategyLine): List<List<Phrase>> {
    val parts = words[line].orEmpty().lines().map { it.trim() }.filter { it.isNotEmpty() }
    val first = parts.firstOrNull() ?: return emptyList()
    val startsLikeASentence = first[0].isUpperCase() && first.getOrNull(1)?.isLowerCase() == true
    val colon = if (parts.size > 1 || startsLikeASentence) ":" else ""
    return listOf(listOf(app(line.start + colon), mine(first.ended))) + parts.drop(1).map { listOf(mine(it.ended)) }
}
