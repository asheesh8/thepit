package com.asheesh8.tradejournal.data.notices

import com.asheesh8.tradejournal.rules.json
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlinx.serialization.builtins.ListSerializer

class NoticeTest {
    private val at = Instant.parse("2027-01-01T15:07:00Z")

    private fun notice(
        name: String,
        kind: Notice.Kind,
        trade: String? = null,
        post: String? = null,
    ) =
        Notice(
            id = name + kind,
            kind = kind,
            name = name,
            market = if (trade == null) null else "MES",
            tradeId = trade,
            postId = post,
            at = at,
        )

    @Test
    fun readsWhatTheServerSends() {
        val text =
            """[{"id":"f1","kind":"follow","who":"kofi","photo":null,"symbol":null,"words":null,""" +
                """"entry":null,"post":null,"at":"2027-01-01T15:07:00.25+00:00"}]"""
        val notice = json.decodeFromString(ListSerializer(Notice.serializer()), text).single()
        assertEquals("kofi started following me", "${notice.name} ${notice.deed}")
        assertEquals(at.plusMillis(250), notice.at)
        assertNull(notice.subject)
    }

    @Test
    fun saysWhatItIsAbout() {
        assertEquals("gave my MES trade props", notice("kofi", Notice.Kind.Props, trade = "1").deed)
        assertEquals("wrote on my post", notice("kofi", Notice.Kind.Comment, post = "1").deed)
        assertEquals(
            "called out my MES trade",
            notice("kofi", Notice.Kind.Callout, trade = "1").deed,
        )
    }

    @Test
    fun propsForTheSameThingShareALine() {
        val notices =
            listOf(
                notice("kofi", Notice.Kind.Props, trade = "1"),
                notice("dee", Notice.Kind.Comment, trade = "1"),
                notice("marcus", Notice.Kind.Props, trade = "1"),
                notice("lena", Notice.Kind.Props, post = "1"),
                notice("ann", Notice.Kind.Props, trade = "1"),
                notice("dee", Notice.Kind.Comment, trade = "1"),
            )
        val lines = notices.groupIntoLines().map { "${it.notice.name} ${it.deed}" }
        val expected =
            listOf(
                "kofi and 2 others gave my MES trade props",
                "dee wrote on my MES trade",
                "lena gave my post props",
                "dee wrote on my MES trade",
            )
        assertEquals(expected, lines)
    }
}
