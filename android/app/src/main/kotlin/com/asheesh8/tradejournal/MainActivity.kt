package com.asheesh8.tradejournal

import android.app.Application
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
import com.asheesh8.tradejournal.rules.Ledger
import com.asheesh8.tradejournal.rules.LiveFloor
import com.asheesh8.tradejournal.rules.PitBoss
import com.asheesh8.tradejournal.rules.Playbook
import com.asheesh8.tradejournal.rules.Store
import com.asheesh8.tradejournal.rules.Sync
import java.io.File
import kotlinx.coroutines.MainScope

class PitApp : Application() {
    /** Outlives the screen, so turning a tablet doesn't read everything again. */
    var pit: Pit? = null

    override fun onCreate() {
        super.onCreate()
        Familjen = FontFamily(
            Font(R.font.familjen_grotesk_regular, FontWeight.Normal), Font(R.font.familjen_grotesk_medium, FontWeight.Medium), Font(R.font.familjen_grotesk_bold, FontWeight.Bold),
        )
    }

    fun kept(): Pit {
        val store = Store(File(filesDir, "check-ins.json"))
        val ledger = Ledger(File(filesDir, "ledger.json"))
        val scope = MainScope()
        val sync = Sync(Home.server, File(filesDir, "account.json"), PhoneSecrets(this), store, ledger, scope, packageManager.getPackageInfo(packageName, 0).versionName.orEmpty())
        val playbook = Playbook(File(filesDir, "playbook.json"))
        return Pit(store, ledger, sync, playbook, Floor(if (Home.server == null) pretend(ledger) else LiveFloor(sync), File(filesDir, "floor.json")), PitBoss(File(filesDir, "pit-boss.json"), sync, ledger), scope)
    }
}

class MainActivity : ComponentActivity() {
    private lateinit var pit: Pit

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
        val phone = Phone(this)
        setContent { Root(pit, phone) }
    }

    override fun onResume() { super.onResume(); pit.refresh(); pit.sync.soon(0) }

    /** On the way out too, in case something was just written. */
    override fun onStop() { super.onStop(); pit.sync.soon(0) }

    override fun onSaveInstanceState(outState: Bundle) { super.onSaveInstanceState(outState); outState.putString(PLACE, pit.place) }

    private companion object { const val PLACE = "place" }
}
