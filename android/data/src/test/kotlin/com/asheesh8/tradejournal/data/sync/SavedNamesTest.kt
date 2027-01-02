package com.asheesh8.tradejournal.data.sync

import com.asheesh8.tradejournal.data.floor.FloorItem
import com.asheesh8.tradejournal.data.floor.FloorReply
import com.asheesh8.tradejournal.data.floor.Relation
import com.asheesh8.tradejournal.data.floor.ReportReason
import com.asheesh8.tradejournal.rules.Argument
import com.asheesh8.tradejournal.rules.Body
import com.asheesh8.tradejournal.rules.Goal
import com.asheesh8.tradejournal.rules.Habit
import com.asheesh8.tradejournal.rules.HabitAnswer
import com.asheesh8.tradejournal.rules.Handled
import com.asheesh8.tradejournal.rules.Hit
import com.asheesh8.tradejournal.rules.HoldReason
import com.asheesh8.tradejournal.rules.Level
import com.asheesh8.tradejournal.rules.LimitRule
import com.asheesh8.tradejournal.rules.Limits
import com.asheesh8.tradejournal.rules.MoneyKind
import com.asheesh8.tradejournal.rules.Mood
import com.asheesh8.tradejournal.rules.Promise
import com.asheesh8.tradejournal.rules.Push
import com.asheesh8.tradejournal.rules.Setup
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Sleep
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Waited
import com.asheesh8.tradejournal.rules.Want
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.descriptors.elementNames

/**
 * The word each answer is saved under, on this phone, in the account and on the iPhone. A name in the code can change.
 * These can't, or old entries stop opening.
 */
class SavedNamesTest {
    @OptIn(ExperimentalSerializationApi::class)
    private fun check(saved: String, serializer: KSerializer<*>) =
        assertEquals(saved, serializer.descriptor.elementNames.joinToString(" "))

    @Test
    fun theCheckInsAnswers() {
        check("under5 fiveToSix sixToSeven sevenPlus", Sleep.serializer())
        check("calm sharp tired anxious angry hyped", Mood.serializer())
        check("nothing loss money bored missingOut", Push.serializer())
        check("no madeRight notRight", Argument.serializer())
        check("fine drinking high sick", Body.serializer())
        check("sweep failedGap fourHourGap openingRange failedBreakout own none", Setup.serializer())
        check("asiaHigh asiaLow londonHigh londonLow newYorkHigh newYorkLow", Level.serializer())
        check("walkAway stopForDay oneMicro", Promise.serializer())
        check("gym walk run", Habit.serializer())
        check("done later notToday", HabitAnswer.serializer())
    }

    @Test
    fun theTradesAnswers() {
        check("short long", Side.serializer())
        check("chased gettingBack tooBig movedStop bored missingIt", Tag.serializer())
        check("nextSetup moneyBack", Want.serializer())
        check("leftAlone tookEarly movedStop closedScared", Handled.serializer())
        check("twoLosses moneyBack", HoldReason.serializer())
    }

    @Test
    fun theClosedDaysAnswers() {
        check("kept pastLoss tooMany sizedUp movedStop", Limits.serializer())
        check("no little hard veryHard", Hit.serializer())
        check("did mostly didNot", Goal.serializer())
        check("came never without", Waited.serializer())
    }

    @Test
    fun accountsAndMoney() {
        check("highestClose highestBalance fixed unknown", LimitRule.serializer())
        check("fee payout", MoneyKind.serializer())
    }

    @Test
    fun whatTheFloorSends() {
        check("trade post", FloorItem.Kind.serializer())
        check("comment post_comment callout callout_reply", FloorReply.Kind.serializer())
        assertEquals(listOf("trade", "post"), FloorItem.Kind.entries.map { it.key })
        assertEquals(listOf("all", "mutual", "blocked"), Relation.entries.map { it.key })
        assertEquals("hateful harassing sexual selling other", ReportReason.entries.joinToString(" ") { it.key })
    }

    @Test
    fun whatTravelsToTheAccount() {
        val kinds = SyncedItems.Kind.entries
        assertEquals("account state trade closing money week checkin", kinds.joinToString(" ") { it.key })
        for (kind in kinds) assertEquals(kind, SyncedItems.Kind.of(kind.key))
    }
}
