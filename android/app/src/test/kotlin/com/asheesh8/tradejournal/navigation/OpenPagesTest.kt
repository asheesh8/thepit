package com.asheesh8.tradejournal.navigation

import kotlin.test.Test
import kotlin.test.assertEquals

/** Back goes to the page that was open before. */
class OpenPagesTest {
    private val settings = OpenPages().goTo(Page.Settings)

    @Test
    fun backGoesThroughThePagesInTheOrderTheyWereOpened() {
        val pages = settings.open(Page.News).open(Page.NewsDates)
        assertEquals(Page.News, pages.behind)
        assertEquals(settings, pages.back().back())
    }

    @Test
    fun aPageInThePlaceOfAnotherGoesBackToWhereThatOneWouldHaveGone() {
        val pages = settings.open(Page.News).goTo(Page.About)
        assertEquals(Page.Settings, pages.behind)
        assertEquals(settings, pages.back())
    }

    @Test
    fun theTabsHaveNothingBehindThem() {
        val tabs = settings.open(Page.News).goTo(Page.Tabs)
        assertEquals(OpenPages(), tabs)
        assertEquals(tabs, tabs.back())
    }
}
