package com.asheesh8.tradejournal

import androidx.compose.runtime.Composable
import com.asheesh8.tradejournal.rules.Sync

/** What is kept about the trader: their ThePit account, and what is on this phone. */
@Composable
fun AccountAndDataView() {
    val pit = LocalPit.current
    val sync = pit.sync
    val hasServer = sync.server != null
    Page("My account and data") {
        Block {
            if (hasServer) {
                val name = "My ${LocalPlatform.current.appName} account"
                Detail(name, accountSaid(sync), first = true) { pit.open(Page.ThePitAccount) }
            }
            val where = if (sync.isOn) "Here and in my account" else "On this phone"
            Detail("My data", where, first = !hasServer) { pit.open(Page.About) }
            if (pit.floor.home?.isOpen == true)
                Detail("People I blocked") { pit.open(Page.BlockedPeople) }
        }
    }
}

private fun accountSaid(sync: Sync) =
    when {
        sync.isOn -> "Signed in"
        sync.trouble == Sync.Trouble.SignedOut -> "Signed out"
        else -> "Off"
    }

/** Links that open outside the app. */
@Composable
fun PrivacyAndHelpView() {
    val platform = LocalPlatform.current
    Page("Privacy and help") {
        Block {
            Links.privacy?.let { link -> Detail("Privacy", first = true) { platform.open(link) } }
            Links.contact?.let { link ->
                Detail("Get help", first = Links.privacy == null) { platform.open(link) }
            }
        }
    }
}
