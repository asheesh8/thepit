package com.asheesh8.tradejournal.data.floor

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Which addresses can be put on a page. The website would have taken the bad ones. */
class ResourceLinkTest {
    @Test
    fun anAddressMayLeaveOffItsStart() {
        assertEquals(
            "https://youtube.com/watch?v=abc&t=1",
            readWebAddress(" youtube.com/watch?v=abc&t=1 "),
        )
        assertEquals("http://Example.com:8080", readWebAddress("http://Example.com:8080"))
        assertEquals("youtube.com", readSiteName("https://www.YouTube.com/watch?v=abc"))
    }

    @Test
    fun nothingElseIsAnAddress() {
        for (bad in badAddresses) assertNull(readWebAddress(bad), bad)
        assertEquals("", readSiteName("javascript:alert(1)"))
    }

    companion object {
        val badAddresses =
            listOf(
                "",
                "youtube",
                "javascript:alert(1)",
                "JavaScript://example.com/%0aalert(1)",
                "data:text/html,x",
                "file:///etc/passwd",
                "https://bank.example@evil.example/",
                "https://example.com/\"onclick=",
                "https://example.com/a b",
                "http://",
                "https://example.com/" + "a".repeat(ResourceLink.LONGEST_ADDRESS),
            )
    }
}
