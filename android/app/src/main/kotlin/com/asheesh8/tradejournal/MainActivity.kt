package com.asheesh8.tradejournal

import android.app.Application
import android.app.KeyguardManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.lifecycle.lifecycleScope
import com.asheesh8.tradejournal.calls.PhoneBell
import com.asheesh8.tradejournal.calls.PhoneCallTools
import com.asheesh8.tradejournal.data.calls.Calls
import com.asheesh8.tradejournal.data.calls.LiveCalls
import com.asheesh8.tradejournal.data.calls.LiveLine
import com.asheesh8.tradejournal.data.floor.FloorService
import com.asheesh8.tradejournal.data.floor.LiveFloorService
import com.asheesh8.tradejournal.data.journal.CheckInStore
import com.asheesh8.tradejournal.data.journal.Ledger
import com.asheesh8.tradejournal.data.notices.Interruptions
import com.asheesh8.tradejournal.data.notices.PhoneReach
import com.asheesh8.tradejournal.data.pitboss.PitBoss
import com.asheesh8.tradejournal.data.strategies.Playbook
import com.asheesh8.tradejournal.data.sync.Sync
import com.asheesh8.tradejournal.floor.Floor
import com.asheesh8.tradejournal.shared.Familjen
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
    val bell by lazy { PhoneBell(this, scope) }

    /** Shows the phone's own question about a permission. Only a page that is open can ask it. */
    var askPermission: (suspend (String) -> Boolean)? = null

    /** Shows the phone's own question about showing the screen. */
    var askForScreen: (suspend () -> Intent?)? = null

    /** The app was on the screen since it started. Google can also start it without showing anything. */
    var hasBeenOpened = false

    override fun onCreate() {
        super.onCreate()
        messages = GoogleLine(this, ServerSettings.google)
        Familjen =
            FontFamily(
                Font(R.font.familjen_grotesk_regular, FontWeight.Normal),
                Font(R.font.familjen_grotesk_medium, FontWeight.Medium),
                Font(R.font.familjen_grotesk_bold, FontWeight.Bold),
            )
    }

    fun kept(): Pit {
        val store = CheckInStore(File(filesDir, "check-ins.json"))
        val ledger = Ledger(File(filesDir, "ledger.json"))
        val sync =
            Sync(
                ServerSettings.server,
                File(filesDir, "account.json"),
                PhoneSecrets(this),
                store,
                ledger,
                scope,
                packageManager.getPackageInfo(packageName, 0).versionName.orEmpty(),
            )
        val playbook = Playbook(File(filesDir, "playbook.json"))
        val floorService = if (ServerSettings.server == null) pretend(ledger) else LiveFloorService(sync)
        return Pit(
            store,
            ledger,
            sync,
            playbook,
            Floor(floorService, File(filesDir, "floor.json")),
            PitBoss(File(filesDir, "pit-boss.json"), sync, ledger),
            Interruptions(File(filesDir, INTERRUPTIONS)),
            CloseReminders(this),
            scope,
            reach(sync),
            makeCalls(sync, floorService),
        )
    }

    private fun makeCalls(sync: Sync, service: FloorService?): Calls? {
        val server = ServerSettings.server
        if (service !is LiveFloorService || server == null) return pretendCalls(service, scope)
        val live = LiveLine(server, scope, findToken = sync::findAccess)
        val tools = PhoneCallTools(this, bell, scope)
        return Calls(LiveCalls(sync, service), live, tools, scope) { sync.user }.also { bell.calls = it }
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

    /** Someone calls, and the app may not even be open. */
    fun hearCall(room: String) {
        scope.launch {
            val pit = pit ?: kept().also { pit = it }
            pit.calls?.hearInvitation(room)
        }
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
        pit = app.pit ?: app.start(intent).also { app.pit = it }
        if (!app.hasBeenOpened) savedInstanceState?.getString(PLACE)?.let(pit::restore)
        app.hasBeenOpened = true
        // The app draws behind the clock and the gesture bar. Their signs follow its colors: see Phone.Bars.
        enableEdgeToEdge(
            SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT),
            SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
        phone = Phone(this)
        setContent { Root(pit, phone) }
        if (savedInstanceState == null) openPageOf(intent)
        lifecycleScope.launch { snapshotFlow { isCallOpen }.collect { coverLock(it) } }
    }

    private val isCallOpen
        get() = pit.calls?.run { isOpen && call != null } == true

    /** A call shows over a locked phone. The journal never does, so this ends when the call's page closes. */
    private fun coverLock(isOn: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(isOn)
            setTurnScreenOn(isOn)
            return
        }
        coverLockOnAndroid8(isOn)
    }

    /** Android 8.0's own screen crashes when an app covers a lock that isn't there, so this looks first. */
    @Suppress("DEPRECATION")
    private fun coverLockOnAndroid8(isOn: Boolean) {
        val turnsScreenOn = WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        val showsOverLock = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
        if (!isOn) {
            window.clearFlags(turnsScreenOn or showsOverLock)
            return
        }
        window.addFlags(turnsScreenOn)
        val isLocked = getSystemService(KeyguardManager::class.java).isKeyguardLocked
        if (isLocked) window.addFlags(showsOverLock)
    }

    /** A notification was tapped while the app was open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openPageOf(intent)
    }

    private fun openPageOf(intent: Intent) {
        if (intent.getBooleanExtra(CloseReminders.OPENS_CLOSING, false)) pit.openClosing()
        intent.getStringExtra(MessageNotifications.OPENS_CHAT)?.let(pit::openChat)
        openCallOf(intent)
    }

    /** The notification of a call was tapped, or its Answer button. */
    private fun openCallOf(intent: Intent) {
        val calls = pit.calls ?: return
        val id = intent.getStringExtra(CallNotifications.OPENS_CALL) ?: return
        if (calls.call?.id != id) return
        calls.isOpen = true
        coverLock(true)
        if (intent.getBooleanExtra(CallNotifications.ANSWERS, false)) pit.work { calls.answer() }
    }

    override fun onStart() {
        super.onStart()
        (application as PitApp).isOnScreen = true
        (application as PitApp).askPermission = phone::askPermission
        (application as PitApp).askForScreen = phone::askForScreen
    }

    override fun onResume() {
        super.onResume()
        phone.lookAtNotificationPermission()
        pit.refresh()
        pit.sync.soon(0)
    }

    /** On the way out too, in case something was just written. */
    override fun onStop() {
        super.onStop()
        (application as PitApp).isOnScreen = false
        pit.sync.soon(0)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(PLACE, pit.place)
    }

    private companion object {
        const val PLACE = "place"
    }
}
