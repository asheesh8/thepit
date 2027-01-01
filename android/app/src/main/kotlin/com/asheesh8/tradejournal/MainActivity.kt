package com.asheesh8.tradejournal

import android.app.Application
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.asheesh8.tradejournal.rules.Interruptions
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.LiveFloor
import com.asheesh8.tradejournal.rules.PhoneReach
import com.asheesh8.tradejournal.rules.PitBoss
import com.asheesh8.tradejournal.rules.Playbook
import com.asheesh8.tradejournal.rules.Store
import com.asheesh8.tradejournal.rules.Sync
import java.io.File
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

class PitApp : Application() {
    /** Outlives the screen, so turning a tablet doesn't read everything again. */
    var pit: Pit? = null
    lateinit var messages: GoogleLine
        private set
    /** The trader is looking at the app. */
    @Volatile var isOnScreen = false
    private val scope = MainScope()

    override fun onCreate() {
        super.onCreate()
        messages = GoogleLine(this, Home.google)
        Familjen = FontFamily(
            Font(R.font.familjen_grotesk_regular, FontWeight.Normal), Font(R.font.familjen_grotesk_medium, FontWeight.Medium), Font(R.font.familjen_grotesk_bold, FontWeight.Bold),
        )
    }

    fun kept(): Pit {
        val store = Store(File(filesDir, "check-ins.json"))
        val ledger = Ledger(File(filesDir, "ledger.json"))
        val sync = Sync(Home.server, File(filesDir, "account.json"), PhoneSecrets(this), store, ledger, scope, packageManager.getPackageInfo(packageName, 0).versionName.orEmpty())
        val playbook = Playbook(File(filesDir, "playbook.json"))
        val floorHome = if (Home.server == null) pretend(ledger) else LiveFloor(sync)
        return Pit(
            store, ledger, sync, playbook, Floor(floorHome, File(filesDir, "floor.json")),
            PitBoss(File(filesDir, "pit-boss.json"), sync, ledger), Interruptions(File(filesDir, INTERRUPTIONS)),
            CloseReminders(this), scope, reach(sync), pretendCalls(floorHome, scope),
        )
    }

    private fun reach(sync: Sync): PhoneReach {
        val isTest = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        return PhoneReach(sync, messages, PhoneGoodbyes(this), packageName, isTest)
    }

    // Google calls these from a thread of its own, also when the app isn't open. Opening it asks for the address again.

    fun movePhoneTo(address: String) {
        scope.launch { pit?.moveTo(address) }
    }

    fun lookForMessages() {
        scope.launch { pit?.floor?.checkForMessages() }
    }

    companion object {
        const val INTERRUPTIONS = "interruptions.json"
    }
}

class MainActivity : ComponentActivity() {
    private lateinit var pit: Pit
    private lateinit var phone: Phone

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as PitApp
        pit = app.pit ?: app.start(intent).also { opened ->
            app.pit = opened
            savedInstanceState?.getString(PLACE)?.let(opened::restore)
        }
        // The app draws behind the clock and the gesture bar. Their signs follow its colors: see Phone.Bars.
        enableEdgeToEdge(SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT), SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT))
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
        phone = Phone(this)
        setContent { Root(pit, phone) }
        if (savedInstanceState == null) openPageOf(intent)
    }

    /** A notification was tapped while the app was open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openPageOf(intent)
    }

    private fun openPageOf(intent: Intent) {
        if (intent.getBooleanExtra(CloseReminders.OPENS_CLOSING, false)) pit.openClosing()
        intent.getStringExtra(MessageNotifications.OPENS_CHAT)?.let(pit::openChat)
    }

    override fun onStart() {
        super.onStart()
        (application as PitApp).isOnScreen = true
    }

    override fun onResume() { super.onResume(); phone.lookAtNotificationPermission(); pit.refresh(); pit.sync.soon(0) }

    /** On the way out too, in case something was just written. */
    override fun onStop() {
        super.onStop()
        (application as PitApp).isOnScreen = false
        pit.sync.soon(0)
    }

    override fun onSaveInstanceState(outState: Bundle) { super.onSaveInstanceState(outState); outState.putString(PLACE, pit.place) }

    private companion object { const val PLACE = "place" }
}
