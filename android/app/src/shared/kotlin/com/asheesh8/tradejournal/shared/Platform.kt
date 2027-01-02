package com.asheesh8.tradejournal.shared

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.text.font.FontFamily
import com.asheesh8.tradejournal.notices.NotificationPermission
import java.io.File
import java.time.Instant

enum class Fill {
    Name,
    Email,
    Password,
    NewPassword,
}

/**
 * What the screens need from the phone. The screens themselves know nothing about Android, so they can also be drawn
 * and tested on a computer.
 */
interface Platform {
    val appName: String

    /** "9:15 AM", or "09:15" on a phone set to 24 hours. */
    fun time(at: Instant): String

    /** The phone is set to show less movement. */
    val still: Boolean

    fun open(link: String)

    /** Lets the trader choose where to keep a copy of everything. */
    fun saveCopy(text: String)

    /** Lets the trader choose where to keep a picture the app made. */
    fun savePicture(picture: ImageBitmap, name: String)

    /** Hands a picture the app made to another app, to send or to print. */
    fun sendPicture(picture: ImageBitmap, name: String)

    /**
     * Lets the trader choose a picture, then hands back a JPEG no longer than [side] on any side, or null if it
     * couldn't be read.
     */
    fun pickPicture(side: Int, picked: (ByteArray?) -> Unit)

    fun picture(file: File): ImageBitmap?

    /** A picture read from its bytes, about this large on its longest side. */
    fun picture(bytes: ByteArray, side: Int): ImageBitmap?

    val notificationPermission: NotificationPermission

    /** Shows the phone's own question. Its answer shows in [notificationPermission]. */
    fun askToNotify()

    fun openNotificationSettings()

    /** False when this build of the app can't receive anything while it is closed. */
    val isReachableWhenClosed: Boolean

    /** Lets the phone's password manager fill in a field. */
    fun fills(what: Fill): Modifier = Modifier

    /** The system's Back. */
    @Composable fun Back(enabled: Boolean, action: () -> Unit)

    /** Whether the phone is set to dark. */
    @Composable fun night(): Boolean

    /**
     * White signs on a dark color, dark ones on a light color: the clock and battery on the page, the gesture bar on
     * the panel.
     */
    @Composable fun Bars(darkPage: Boolean, darkPanel: Boolean)
}

val LocalPlatform = staticCompositionLocalOf<Platform> { error("No platform") }

/** Familjen Grotesk, loaded by whoever shows the screens. */
lateinit var Familjen: FontFamily

/** The longest side of a chart that is kept. */
const val CHART = 1600
