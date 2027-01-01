package com.asheesh8.tradejournal.rules

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** What somebody's page says beyond their trades. Either part can be empty. */
@Serializable
data class ProfileDetails(
    /** Finishes the sentence "I do this …". */
    val why: String = "",
    val links: List<ResourceLink> = emptyList(),
)

/** What kind of thing a link goes to. The names are the database's. */
@Serializable
enum class LinkCategory(
    /** Over the link on somebody's list. */
    val label: String,
    /** Finishes the sentence "Trading in the Zone is …". */
    val answer: String,
) {
    @SerialName("mentorship") Mentorship("Teacher", "a teacher"),
    @SerialName("psychology") Psychology("Psychology", "my head"),
    @SerialName("strategy") Strategy("Strategy", "a strategy"),
    @SerialName("tools") Tools("Tool", "a tool"),
    @SerialName("other") Other("Other", "something else"),
}

/** A video, book or page that shaped how somebody trades. */
@Serializable
data class ResourceLink(
    val id: String,
    val title: String,
    /** The website once took things that aren't web addresses. Open [webAddress] instead. */
    @SerialName("url") val address: String,
    val category: LinkCategory = LinkCategory.Other,
) {
    val webAddress
        get() = readWebAddress(address)

    /** The site it goes to, so that nobody is surprised by where a tap takes them. */
    val siteName
        get() = readSiteName(address)

    companion object {
        /** The server's limits too. */
        const val LONGEST_TITLE = 100
        const val LONGEST_ADDRESS = 500
    }
}

/**
 * A page on the web, with the site in the first group. The database has the same rule. No quotes or
 * spaces, which could end an address early on the website, and no
 * "https://bank.example@other.example", which looks like the first site and opens the second.
 */
private val webPage =
    Regex(
        """https?://([a-z0-9.-]+\.[a-z0-9-]{2,})(:[0-9]{1,5})?([/?#][^\s\p{Cntrl}"'<>\\]*)?""",
        RegexOption.IGNORE_CASE,
    )

/**
 * What somebody typed as a web address, with https put in front if they left it off. Null for
 * anything else.
 */
fun readWebAddress(typed: String): String? {
    val text = typed.trim()
    val address = if ("://" in text) text else "https://$text"
    return address.takeIf { it.length <= ResourceLink.LONGEST_ADDRESS && webPage.matches(it) }
}

fun readSiteName(address: String): String {
    val match = readWebAddress(address)?.let(webPage::matchEntire) ?: return ""
    return match.groupValues[1].lowercase().removePrefix("www.")
}
