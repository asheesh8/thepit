package com.asheesh8.tradejournal.settings

import androidx.compose.runtime.Composable
import com.asheesh8.tradejournal.LocalPit
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.navigation.Page
import com.asheesh8.tradejournal.shared.Block
import com.asheesh8.tradejournal.shared.BlocksPage
import com.asheesh8.tradejournal.shared.Detail
import com.asheesh8.tradejournal.shared.LocalPlatform

/** What is kept about the trader: their ThePit account, and what is on this phone. */
@Composable
fun AccountAndDataView() {
    val pit = LocalPit.current
    val sync = pit.sync
    val hasServer = sync.server != null
    BlocksPage("My account and data") {
        Block {
            if (hasServer) {
                val name = "My ${LocalPlatform.current.appName} account"
                Detail(name, accountSaid(sync), first = true) { pit.open(Page.ThePitAccount) }
            }
            val where = if (sync.isOn) "Here and in my account" else "On this phone"
            Detail("My data", where, first = !hasServer) { pit.open(Page.About) }
            if (pit.floor.service?.isOpen == true) Detail("People I blocked") { pit.open(Page.BlockedPeople) }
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
    BlocksPage("Privacy and help") {
        Block {
            Links.privacy?.let { link -> Detail("Privacy", first = true) { platform.open(link) } }
            Links.contact?.let { link ->
                Detail("Get help", first = Links.privacy == null) { platform.open(link) }
            }
        }
    }
}
