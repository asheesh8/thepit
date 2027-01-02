package com.asheesh8.tradejournal.navigation

/** The page that is open, and the pages [under] it, oldest first. Back goes to the last of them. */
data class OpenPages(val now: Page = Page.Tabs, val under: List<Page> = emptyList()) {
    val behind: Page
        get() = under.lastOrNull() ?: Page.Tabs

    /** Puts [page] in the place of this one. From the tabs there is nowhere to go back to. */
    fun goTo(page: Page) = OpenPages(page, if (page == Page.Tabs) emptyList() else under)

    /** Opens [page] on top of this one. */
    fun open(page: Page) = OpenPages(page, under + now)

    fun back() = OpenPages(behind, under.dropLast(1))
}
