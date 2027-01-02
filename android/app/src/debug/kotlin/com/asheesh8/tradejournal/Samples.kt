package com.asheesh8.tradejournal

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import com.asheesh8.tradejournal.calls.PretendCalls
import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.data.strategies.Playbook
import com.asheesh8.tradejournal.data.sync.Secrets
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.floor.Floor
import com.asheesh8.tradejournal.floor.PretendFloor
import com.asheesh8.tradejournal.rules.*
import com.asheesh8.tradejournal.rules.Strategy
import com.asheesh8.tradejournal.rules.StrategyLine
import com.asheesh8.tradejournal.rules.TestTrade
import com.asheesh8.tradejournal.rules.WriteUp
import com.asheesh8.tradejournal.rules.mine
import java.io.File
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Made-up days for pictures and tests. Nothing here belongs to a real trader, and none of it is in the app people
 * install.
 */
object Samples {
    /** What the phone was last asked to remind of. Made-up days never really set an alarm. */
    var reminderTimes = emptyList<Instant>()
        private set

    private val reminders = Reminders { reminderTimes = it }

    /** [folder] is emptied first, unless "-keep" is given. */
    fun pit(folder: File, arguments: List<String>): Pit {
        val at = arguments.indexOf("-at")
        Clock.shiftMillis =
            if (at >= 0) Duration.between(Instant.now(), Instant.parse(arguments[at + 1])).toMillis() else 0
        if ("-keep" !in arguments) folder.deleteRecursively()
        val store = CheckInStore(File(folder, "check-ins.json"))
        val ledger = Ledger(File(folder, "ledger.json"))
        val day = TradingDay.at()
        if ("-yesterday" in arguments) yesterday(store, ledger, day.previous)
        if ("-gym" in arguments) store.habit = Habit.Gym
        if ("-demo" in arguments) demo(store, ledger, day)
        if ("-signed" in arguments) store.sign(checkIn(day, Clock.now.minusSeconds(3600)))
        if ("-why" in arguments) store.why = "to be home when my daughter gets out of school"
        // Everything is answered, and only the signing is left.
        if ("-ready" in arguments) store.keep(checkIn(day).copy(signedAt = null))
        if ("-demo" in arguments) store.today(day).account?.let { ledger.useRoomFromCheckIn(it) }
        val playbook = Playbook(File(folder, "playbook.json"))
        if ("-strategies" in arguments) fillPlaybook(playbook, ledger, day)
        val scope = MainScope()
        val secrets =
            object : Secrets {
                override fun read() =
                    Server.Session("u", "trader@example.com", "a", "b", Long.MAX_VALUE).takeIf { "-in" in arguments }

                override fun save(value: Server.Session?) = true
            }
        val account = File(folder, "account.json")
        if ("-in" in arguments) account.writeText("""{"user":"u","email":"trader@example.com"}""")
        val sync =
            Sync(if ("-server" in arguments) pretend(arguments) else null, account, secrets, store, ledger, scope)
        val boss = PitBoss(File(folder, "pit-boss.json"), sync, ledger)
        val service =
            PretendFloor(
                    ledger,
                    File(folder, "pretend-signed"),
                    "-unsigned" !in arguments,
                    "-nobody" in arguments,
                    "-owner" in arguments,
                    "-notices-fail" in arguments,
                )
                .takeIf { "-floor" in arguments }
        val calls = service?.let { PretendCalls(it, scope, arguments) }
        val pit =
            Pit(
                store,
                ledger,
                sync,
                playbook,
                Floor(service, File(folder, "floor.json")),
                boss,
                Interruptions(File(folder, "interruptions.json")),
                reminders,
                scope,
                caller = calls?.mine,
            )
        calls?.play()
        // As if the notification of a message was tapped.
        if ("-message" in arguments) pit.openChat(PretendFloor.MESSAGE_ROOM)
        return pit
    }

    /**
     * Stands in for ThePit's server in pictures. It knows one password and one taken name, and keeps nothing. The real
     * thing is tested in rules/src/test, SyncTest.
     */
    private fun pretend(arguments: List<String>) =
        Server("https://example.invalid", "") { request ->
            val body = request.body?.let { json.parseToJsonElement(it) as? JsonObject } ?: JsonObject(emptyMap())
            fun word(name: String) = body[name]?.jsonPrimitive?.content
            val session =
                """{"access_token":"a","refresh_token":"b","expires_in":3600,"user":{"id":"u","email":"${word("email") ?: "trader@example.com"}"}}"""
            fun trade(n: Int, symbol: String, side: String, pnl: Int?, text: String, hoursAgo: Long) =
                """{"id":"00000000-0000-0000-0000-00000000000$n","symbol":"$symbol","direction":"$side","pnl":$pnl,"reflection":"$text","created_at":"${Clock.now.minusSeconds(hoursAgo * 3600)}"}"""
            if ("trade_context=eq.backtest" in request.address) return@Server Server.Answer(200, "[]")
            val reply =
                when (request.address.substringBefore("?").substringAfterLast("/")) {
                    "token" -> session.takeIf { "refresh_token" in request.address || word("password") == "correct" }
                    "sign-in" ->
                        if (word("password") == "correct") session
                        else
                            return@Server Server.Answer(
                                400,
                                """{"error":"Wrong username or password. You can also sign in with your email."}""",
                            )
                    "signup" -> session
                    "recover" -> "{}".takeIf { '.' in word("email").orEmpty() }
                    "profiles" -> if ("eq.taken" in request.address) """[{"id":"x"}]""" else "[]"
                    "entries" ->
                        "[${trade(1, "NQ", "long", -400, "Practice account. Entered before London high was swept.", 1)},${trade(2, "ES", "short", null, "", 25)}]"
                    "pit-boss" -> {
                        // Long enough to see that it is reading.
                        withContext(Dispatchers.Default) { delay(700) }
                        if ("-boss-done" in arguments) return@Server Server.Answer(429, "{}")
                        if ("-boss-help" in arguments) kindWords else critique
                    }
                    "pinned_rules" ->
                        """[{"id":"1","body":"No trades in the first five minutes."},{"id":"2","body":"Two losses and I’m done."}]"""
                    "prop_accounts",
                    "backtest_reflections" -> "[]"
                    // One other trader has shared one strategy.
                    "strategies" -> if ("is_public=is.true" in request.address) silverBullet else "[]"
                    "sync_journal" ->
                        body
                            .getValue("changes")
                            .jsonArray
                            .mapIndexed { i, change -> JsonObject(change.jsonObject + ("rev" to JsonPrimitive(i + 1))) }
                            .let { """{"rev":${it.size},"items":${JsonArray(it)}}""" }
                    else -> "{}"
                }
            Server.Answer(if (reply == null) 400 else 200, reply.orEmpty())
        }

    /** Written by hand for pictures. No AI was asked. */
    private val critique =
        """{"text":"You had a plan. You chased anyway.","parts":{""" +
            """"verdict":"You had a plan. You chased anyway.",""" +
            """"happened":"You said you’d wait for a sweep of Asia high, then a 5-minute entry. This trade had """ +
            """neither. You wrote “chased it” yourself, so you knew before the $100 was gone.",""" +
            """"right":"You logged it straight away, and you wanted your next setup, not your money back.",""" +
            """"next":"Before you click, say the setup out loud. If you can’t name it, it isn’t in your plan."}}"""

    /** What comes back when a trader writes that they are in trouble. Also written by hand. */
    private val kindWords =
        """{"text":"This matters more than any trade. You don’t have to carry it alone.\n\n""" +
            """Please talk to someone you trust today, or to one of the people below."}"""

    private val silverBullet =
        """[{"id":"6b1f0c1e-3c53-4c53-9a53-0f4c1f9d7a11","user_id":"someone","name":"Silver bullet","is_public":true,""" +
            """"profiles":{"username":"nightdesk"},"setup_conditions":"a fair value gap between 10 and 11",""" +
            """"entry_rules":"price comes back to the gap","stop_rules":"behind the gap",""" +
            """"take_profit_rules":"twice my risk"}]"""

    private fun checkIn(
        day: TradingDay,
        at: Instant? = null,
        sleep: Sleep = Sleep.SixToSeven,
        push: Push = Push.Nothing,
        habit: HabitAnswer? = null,
    ) =
        CheckIn(
            day,
            habit = if (habit == null) null else Habit.Gym,
            habitAnswer = habit,
            sleep = sleep,
            mood = Mood.Calm,
            push = push,
            argument = Argument.No,
            keptGoing = true,
            body = Body.Fine,
            account = Account("Topstep 50K Combine", 700),
            stop = Stop(300, 3),
            setup = Setup.Sweep,
            level = Level.AsiaHigh,
            promise = Promise.WalkAway,
            signedAt = at ?: day.middle.minusSeconds(3 * 3600),
        )

    private fun yesterday(store: CheckInStore, ledger: Ledger, day: TradingDay) {
        store.sign(checkIn(day).copy(account = Account("Topstep 50K", 700), stop = Stop(300, 2)))
        val account =
            PropAccount.new(
                "Topstep 50K",
                50_000,
                2_000,
                LimitRule.HighestClose,
                lock = 50_000,
                balance = 50_200,
                highest = 51_500,
                now = day.middle,
            )
        ledger.change {
            it.copy(
                accounts = listOf(account.typeBalance(50_200, closed = true, now = day.middle)),
                closings =
                    listOf(
                        Closing(
                            day,
                            traded = false,
                            note = "Don’t touch the first five minutes.",
                            signedAt = day.middle,
                        )
                    ),
            )
        }
    }

    /** Twenty-six closed days, three accounts, and some fees. */
    private fun demo(store: CheckInStore, ledger: Ledger, today: TradingDay) {
        val days =
            generateSequence(today.previous) { it.previous }
                .filter { it.year < 2027 || Session.NewYork.hours(it) != null }
                .take(26)
                .toList()
                .reversed()
        val short = setOf(1, 4, 7, 11, 15, 18, 24)
        val broke =
            mapOf(
                1 to Limits.PastLoss,
                4 to Limits.TooMany,
                6 to Limits.MovedStop,
                11 to Limits.TooMany,
                18 to Limits.PastLoss,
                24 to Limits.TooMany,
            )
        val topstep = Plan.all.first { it.name == "50K Combine" }.account(50_200, 51_500)
        val trades = mutableListOf<Trade>()
        val closings = mutableListOf<Closing>()
        days.forEachIndexed { i, day ->
            store.sign(
                checkIn(
                    day,
                    sleep = if (i in short) Sleep.FiveToSix else Sleep.SevenPlus,
                    push = if (i % 4 == 1) Push.Loss else Push.Nothing,
                    habit = listOf(HabitAnswer.Later, HabitAnswer.Done, HabitAnswer.NotToday)[i % 3],
                )
            )
            val rest = i == 2 || i == 10 || i == 23
            if (!rest)
                for (n in 0 until if (i == 24) 4 else 1 + i % 2) {
                    val off = broke[i] != null && n > 0 || i == 1
                    trades +=
                        Trade(
                            at = day.middle.plusSeconds(n * 360L - 7200),
                            day = day,
                            result = if (off) -listOf(80, 120, 95, 140)[n % 4] else if (i % 3 == 0) 220 else -75,
                            side = if (n % 2 == 0) Side.Short else Side.Long,
                            market = if (i % 5 == 0) "MES" else "MNQ",
                            account = topstep.id,
                            inPlan = !off,
                            tag = if (off) (if (i == 4) Tag.Bored else Tag.Chased) else null,
                            handled = if (off) null else Handled.LeftAlone,
                        )
                }
            closings +=
                Closing(
                    day,
                    traded = !rest,
                    kept = if (rest) null else broke[i] ?: Limits.Kept,
                    hit = if (rest) null else Hit.Little,
                    note = if (i == 25) "wait for the sweep, don’t guess it" else "",
                    signedAt = day.middle,
                )
        }
        ledger.change {
            it.copy(
                trades = trades,
                closings = closings,
                accounts =
                    listOf(
                        topstep,
                        PropAccount.new(
                            "Apex 50K intraday",
                            50_000,
                            2_000,
                            LimitRule.HighestBalance,
                            target = 3_000,
                            rulesChecked = Plan.checked,
                            balance = 51_000,
                            highest = 51_350,
                        ),
                        PropAccount.new("Lucid 25K", 25_000, 0, LimitRule.Unknown),
                    ),
                money =
                    listOf(
                        Money(kind = MoneyKind.Fee, amount = 165, account = "Apex 50K intraday", day = today),
                        Money(kind = MoneyKind.Fee, amount = 95, account = "Topstep 50K Combine", day = today),
                    ),
            )
        }
    }

    /** Two strategies, a run of tests, a write-up, and a few real trades of the first one. */
    private fun fillPlaybook(playbook: Playbook, ledger: Ledger, today: TradingDay) {
        val before = today.previous.middle
        val sweep = Strategy(name = "London sweep", words = sweepWords, at = before)
        val gap = Strategy(name = "4-hour gap fade", words = gapWords, at = today.previous.previous.middle)
        val results = listOf(1, -1, 2, -1, -1, 3, 2, -1, 0, 1, -1, 2, -1, 2)
        val tests = results.mapIndexed { i, result ->
            TestTrade(
                strategy = sweep.id,
                at = before.plusSeconds(i * 60L),
                side = if (i % 3 == 0) Side.Short else Side.Long,
                market = "MNQ",
                result = result * 100.0,
                risk = 100.0,
                note = if (i == 5) "waited for the second sweep" else "",
            )
        }
        val writeUp =
            WriteUp(
                strategy = sweep.id,
                title = "${tests.size} tests, ${today.previous.short}",
                body = "it works best in the first hour",
                tests = tests.size,
                lesson = "wait for the close",
                next = "test 20 more before I trade it",
                at = before.plusSeconds(3600),
            )
        val desks = mapOf(sweep.id to Playbook.Desk("MNQ", risk = 100))
        playbook.keep { Playbook.Book(listOf(sweep, gap), tests, listOf(writeUp), desks) }
        ledger.change { book ->
            val trades =
                book.trades.mapIndexed { i, trade ->
                    if (trade.inPlan && i % 5 == 0) trade.copy(strategy = sweep.id) else trade
                }
            book.copy(trades = trades)
        }
    }

    private val sweepWords =
        mapOf(
            StrategyLine.Setup to "a sweep of London low",
            StrategyLine.Entry to "the 5-minute closes back inside",
            StrategyLine.Stop to "past the sweep",
            StrategyLine.Target to "the other side of the range",
            StrategyLine.Risk to "$100, two tries a day",
            StrategyLine.Mistakes to "getting in before the sweep",
            StrategyLine.Mantra to "no sweep, no trade",
        )

    /** The way people write on the website. */
    private val gapWords =
        mapOf(
            StrategyLine.Market to "NQ, ES",
            StrategyLine.Setup to "Price trades into an open 4-hour gap.\nAsia range is small.",
            StrategyLine.Entry to "First 5-minute close back out of the gap",
        )
}
