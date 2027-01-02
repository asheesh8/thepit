package com.asheesh8.tradejournal.data.floor

import com.asheesh8.tradejournal.data.sync.LocalServer
import com.asheesh8.tradejournal.data.sync.Server
import com.asheesh8.tradejournal.rules.Side
import com.asheesh8.tradejournal.rules.Tag
import com.asheesh8.tradejournal.rules.Trade
import java.util.UUID
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import org.junit.Assume

/** What every test of the Floor's pages needs: traders with a phone and a name, and the ways a server says no. */
abstract class LocalFloor : LocalServer() {
    /** A trader with a phone, signed in, with a name of their own. */
    protected inner class Trader(val person: Person) {
        val id = person.id
        val phone = Phone()
        val floor = LiveFloorService(phone.sync)

        suspend fun log(result: Int, tag: Tag? = null, note: String = ""): Trade {
            val trade =
                Trade(
                    result = result,
                    side = Side.Short,
                    market = "MNQ",
                    inPlan = tag == null,
                    tag = tag,
                    note = note,
                )
            phone.ledger.add(trade, null)
            phone.settle()
            return trade
        }

        suspend fun sees(id: String) = floor.feed().any { it.id.equals(id, true) }
    }

    protected suspend fun trader(name: String): Trader {
        val trader = Trader(person("${name}_${UUID.randomUUID().toString().take(6)}"))
        trader.phone.signIn(trader.person)
        return trader
    }

    /** These rules aren't in the schema.sql on main yet. */
    protected fun newer() = Assume.assumeTrue(isNewer)

    protected val isNewer
        get() = System.getenv("NEWER") == "yes"

    protected suspend fun says(status: Int, work: suspend () -> Unit) {
        assertEquals(status, assertFailsWith<Server.Failure.TurnedDown> { work() }.status)
    }

    protected suspend fun refused(work: suspend () -> Unit) {
        assertFailsWith<Server.Failure.Refused> { work() }
    }

    protected companion object {
        /** What the database answers when somebody may not do something, and when a value breaks a rule. */
        const val NOT_ALLOWED = "42501"
        const val BREAKS_A_CHECK = "23514"
    }
}
