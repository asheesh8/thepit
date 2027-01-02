package com.asheesh8.tradejournal

import android.Manifest
import android.animation.ValueAnimator
import android.app.Activity
import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.format.DateFormat
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.CreateDocument
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.activity.result.contract.ActivityResultContracts.RequestPermission
import androidx.activity.result.contract.ActivityResultContracts.StartActivityForResult
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import androidx.core.content.edit
import androidx.core.net.toUri
import androidx.core.view.WindowCompat
import androidx.lifecycle.lifecycleScope
import com.asheesh8.tradejournal.notices.NotificationPermission
import com.asheesh8.tradejournal.shared.CHART
import com.asheesh8.tradejournal.shared.Fill
import com.asheesh8.tradejournal.shared.Platform
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What the screens ask of a real phone. Made before the activity starts, as its two pickers have to be. */
class Phone(private val activity: ComponentActivity) : Platform {
    override val appName = activity.getString(R.string.app_name)

    override fun time(at: Instant): String =
        DateTimeFormatter.ofPattern(if (DateFormat.is24HourFormat(activity)) "HH:mm" else "h:mm a", Locale.US)
            .format(at.atZone(ZoneId.systemDefault()))

    override val still
        get() = !ValueAnimator.areAnimatorsEnabled()

    override fun open(link: String) {
        try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, link.toUri()))
        } catch (_: ActivityNotFoundException) {
            tell("This phone has no app for that.")
        }
    }

    private fun tell(what: String) = Toast.makeText(activity, what, Toast.LENGTH_LONG).show()

    private var copy = ""
    private val copyTo =
        activity.registerForActivityResult(CreateDocument("application/json")) { place ->
            if (place == null) return@registerForActivityResult
            val text = copy
            activity.lifecycleScope.launch {
                val saved =
                    text.isNotEmpty() &&
                        withContext(Dispatchers.IO) {
                            try {
                                activity.contentResolver.openOutputStream(place, "wt")?.use {
                                    it.write(text.toByteArray())
                                } != null
                            } catch (_: IOException) {
                                false
                            } catch (_: SecurityException) {
                                false
                            }
                        }
                tell(if (saved) "Copy saved." else "That copy didn’t save. Try again.")
            }
        }

    override fun saveCopy(text: String) {
        copy = text
        try {
            copyTo.launch("$appName.json")
        } catch (_: ActivityNotFoundException) {
            tell("This phone has nowhere to save files.")
        }
    }

    private var pictureToSave: Bitmap? = null
    private val savePictureTo =
        activity.registerForActivityResult(CreateDocument("image/png")) { place ->
            val picture = pictureToSave
            pictureToSave = null
            if (place == null) return@registerForActivityResult
            activity.lifecycleScope.launch {
                val isSaved = picture != null && withContext(Dispatchers.IO) { writePicture(picture, place) }
                tell(if (isSaved) "Picture saved." else "That picture didn’t save. Try again.")
            }
        }

    override fun savePicture(picture: ImageBitmap, name: String) {
        pictureToSave = picture.asAndroidBitmap()
        try {
            savePictureTo.launch(name)
        } catch (_: ActivityNotFoundException) {
            tell("This phone has nowhere to save files.")
        }
    }

    private fun writePicture(picture: Bitmap, place: Uri): Boolean =
        try {
            val out = activity.contentResolver.openOutputStream(place, "wt")
            out?.use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) } ?: false
        } catch (_: IOException) {
            false
        } catch (_: SecurityException) {
            false
        }

    override fun sendPicture(picture: ImageBitmap, name: String) {
        activity.lifecycleScope.launch {
            val file = withContext(Dispatchers.IO) { keepForSending(picture.asAndroidBitmap(), name) }
            if (file == null) return@launch tell("That picture couldn’t be made. Try again.")
            val link = FileProvider.getUriForFile(activity, "${activity.packageName}.pictures", file)
            val send = Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, link)
            // The chooser shows the picture itself only when it is given this way too.
            send.clipData = ClipData.newRawUri(name, link)
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(Intent.createChooser(send, null))
        }
    }

    /** One picture at a time, in the folder that Android may empty. */
    private fun keepForSending(picture: Bitmap, name: String): File? =
        try {
            val folder = File(activity.cacheDir, "sent")
            folder.deleteRecursively()
            folder.mkdirs()
            val file = File(folder, name)
            val isWritten = file.outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
            file.takeIf { isWritten }
        } catch (_: IOException) {
            null
        }

    private var picked: ((ByteArray?) -> Unit)? = null
    private var side = CHART
    private val picker =
        activity.registerForActivityResult(PickVisualMedia()) { picture ->
            val then = picked ?: return@registerForActivityResult
            picked = null
            if (picture != null)
                activity.lifecycleScope.launch { then(withContext(Dispatchers.IO) { small(picture, side) }) }
        }

    override fun pickPicture(side: Int, picked: (ByteArray?) -> Unit) {
        this.picked = picked
        this.side = side
        picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
    }

    override fun picture(file: File): ImageBitmap? = BitmapFactory.decodeFile(file.path)?.asImageBitmap()

    override fun picture(bytes: ByteArray, side: Int): ImageBitmap? {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
        // Halved while reading until it is less than twice as large as it is shown.
        val half = Integer.highestOneBit((maxOf(size.outWidth, size.outHeight) / side).coerceAtLeast(1))
        return BitmapFactory.decodeByteArray(
                bytes,
                0,
                bytes.size,
                BitmapFactory.Options().apply { inSampleSize = half },
            )
            ?.asImageBitmap()
    }

    /** The picture as a JPEG no longer than [side] on any side, the right way up. */
    private fun small(picture: Uri, side: Int): ByteArray? =
        try {
            val bitmap = if (Build.VERSION.SDK_INT >= 28) decode(picture, side) else decodeOnOldPhones(picture, side)
            bitmap?.let {
                ByteArrayOutputStream().also { out -> it.compress(Bitmap.CompressFormat.JPEG, 80, out) }.toByteArray()
            }
        } catch (_: IOException) {
            null
        } catch (_: SecurityException) {
            null
        }

    @androidx.annotation.RequiresApi(28)
    private fun decode(picture: Uri, side: Int) =
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(activity.contentResolver, picture)) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val scale = side.toFloat() / maxOf(info.size.width, info.size.height)
            if (scale < 1)
                decoder.setTargetSize(
                    (info.size.width * scale).toInt().coerceAtLeast(1),
                    (info.size.height * scale).toInt().coerceAtLeast(1),
                )
        }

    private fun decodeOnOldPhones(picture: Uri, side: Int): Bitmap? {
        fun <T> read(what: (java.io.InputStream) -> T): T? =
            activity.contentResolver.openInputStream(picture)?.use(what)
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        read { BitmapFactory.decodeStream(it, null, size) }
        val longest = maxOf(size.outWidth, size.outHeight)
        if (longest <= 0) return null
        // Halved while reading, so a large photo doesn't run out of memory, then brought to size.
        val rough =
            read {
                BitmapFactory.decodeStream(
                    it,
                    null,
                    BitmapFactory.Options().apply {
                        inSampleSize = Integer.highestOneBit((longest / side).coerceAtLeast(1))
                    },
                )
            } ?: return null
        val turn =
            when (read { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }) {
                3 -> 180f
                6 -> 90f
                8 -> 270f
                else -> 0f
            }
        val scale = minOf(1f, side.toFloat() / maxOf(rough.width, rough.height))
        return Bitmap.createBitmap(
            rough,
            0,
            0,
            rough.width,
            rough.height,
            Matrix().apply {
                postScale(scale, scale)
                postRotate(turn)
            },
            true,
        )
    }

    // Android 13 asks the trader first. Before that the app may notify until it is told not to.

    override var notificationPermission by mutableStateOf(readNotificationPermission())
        private set

    override val isReachableWhenClosed = ServerSettings.google != null

    private val notificationQuestion =
        activity.registerForActivityResult(RequestPermission()) { lookAtNotificationPermission() }

    private var permissionAnswer: CompletableDeferred<Boolean>? = null
    private val permissionQuestion =
        activity.registerForActivityResult(RequestPermission()) { permissionAnswer?.complete(it) }

    /** Waits for the trader's answer. After two times no, Android says no without asking. */
    suspend fun askPermission(name: String): Boolean {
        val answer = CompletableDeferred<Boolean>()
        permissionAnswer = answer
        permissionQuestion.launch(name)
        return answer.await()
    }

    private var screenAnswer: CompletableDeferred<Intent?>? = null
    private val screenQuestion =
        activity.registerForActivityResult(StartActivityForResult()) { answer ->
            val isYes = answer.resultCode == Activity.RESULT_OK
            screenAnswer?.complete(answer.data.takeIf { isYes })
        }

    /** Android's own question, with its warning about what others get to see. Null after a no. */
    suspend fun askForScreen(): Intent? {
        val answer = CompletableDeferred<Intent?>()
        screenAnswer = answer
        val projection = activity.getSystemService(MediaProjectionManager::class.java)
        val question =
            if (Build.VERSION.SDK_INT < 34) projection.createScreenCaptureIntent()
            // The app says that they see the whole screen, so that is the only thing to choose.
            else projection.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        try {
            screenQuestion.launch(question)
        } catch (_: ActivityNotFoundException) {
            return null
        }
        return answer.await()
    }

    /** The trader may have changed it in the phone's settings. */
    fun lookAtNotificationPermission() {
        notificationPermission = readNotificationPermission()
    }

    override fun askToNotify() {
        if (Build.VERSION.SDK_INT < 33) return openNotificationSettings()
        answers().edit { putBoolean(ASKED, true) }
        notificationQuestion.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    /** Android shows its question again after one no, and never after two. */
    private fun readNotificationPermission(): NotificationPermission {
        if (NotificationManagerCompat.from(activity).areNotificationsEnabled()) return NotificationPermission.Granted
        if (Build.VERSION.SDK_INT < 33) return NotificationPermission.Refused
        val canAskAgain = activity.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)
        val wasAsked = answers().getBoolean(ASKED, false)
        return if (canAskAgain || !wasAsked) NotificationPermission.NotAsked else NotificationPermission.Refused
    }

    private fun answers() = activity.getSharedPreferences("notification-permission", Context.MODE_PRIVATE)

    override fun openNotificationSettings() {
        val settings = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        settings.putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        try {
            activity.startActivity(settings)
        } catch (_: ActivityNotFoundException) {
            tell("This phone has no such settings.")
        }
    }

    override fun fills(what: Fill) = Modifier.semantics {
        contentType =
            when (what) {
                Fill.Name -> ContentType.Username + ContentType.EmailAddress
                Fill.Email -> ContentType.EmailAddress
                Fill.Password -> ContentType.Password
                Fill.NewPassword -> ContentType.NewPassword
            }
    }

    @Composable override fun Back(enabled: Boolean, action: () -> Unit) = BackHandler(enabled, action)

    @Composable override fun night() = isSystemInDarkTheme()

    @Composable
    override fun Bars(darkPage: Boolean, darkPanel: Boolean) = SideEffect {
        // Older phones with little memory keep these bars black, whatever the app asks for, so there the signs stay
        // white.
        val black = Build.VERSION.SDK_INT < 29 && activity.getSystemService(ActivityManager::class.java).isLowRamDevice
        WindowCompat.getInsetsController(activity.window, activity.window.decorView).run {
            isAppearanceLightStatusBars = !darkPage && !black
            isAppearanceLightNavigationBars = !darkPanel && !black
        }
    }

    private companion object {
        const val ASKED = "asked"
    }
}
