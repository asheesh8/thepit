package com.asheesh8.tradejournal

import android.animation.ValueAnimator
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.text.format.DateFormat
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.CreateDocument
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.core.net.toUri
import androidx.core.view.WindowCompat
import androidx.lifecycle.lifecycleScope
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The longest side of a chart picture that is kept. */
private const val CHART = 1600

/** What the screens ask of a real phone. Made before the activity starts, as its two pickers have to be. */
class Phone(private val activity: ComponentActivity) : Platform {
    override val appName = activity.getString(R.string.app_name)

    override fun time(at: Instant): String =
        DateTimeFormatter.ofPattern(if (DateFormat.is24HourFormat(activity)) "HH:mm" else "h:mm a", Locale.US).format(at.atZone(ZoneId.systemDefault()))

    override val still get() = !ValueAnimator.areAnimatorsEnabled()

    override fun open(link: String) {
        try { activity.startActivity(Intent(Intent.ACTION_VIEW, link.toUri())) } catch (_: ActivityNotFoundException) { tell("There is no browser on this phone.") }
    }

    private fun tell(what: String) = Toast.makeText(activity, what, Toast.LENGTH_LONG).show()

    private var copy = ""
    private val copyTo = activity.registerForActivityResult(CreateDocument("application/json")) { place ->
        if (place == null) return@registerForActivityResult
        val text = copy
        activity.lifecycleScope.launch {
            val saved = text.isNotEmpty() && withContext(Dispatchers.IO) {
                try { activity.contentResolver.openOutputStream(place, "wt")?.use { it.write(text.toByteArray()) } != null } catch (_: IOException) { false } catch (_: SecurityException) { false }
            }
            tell(if (saved) "Copy saved." else "That copy didn’t save. Try again.")
        }
    }
    override fun saveCopy(text: String) {
        copy = text
        try { copyTo.launch("$appName.json") } catch (_: ActivityNotFoundException) { tell("This phone has nowhere to save files.") }
    }

    private var picked: ((ByteArray?) -> Unit)? = null
    private val picker = activity.registerForActivityResult(PickVisualMedia()) { picture ->
        val then = picked ?: return@registerForActivityResult
        picked = null
        if (picture != null) activity.lifecycleScope.launch { then(withContext(Dispatchers.IO) { small(picture) }) }
    }
    override fun pickChart(picked: (ByteArray?) -> Unit) { this.picked = picked; picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) }

    override fun picture(file: File): ImageBitmap? = BitmapFactory.decodeFile(file.path)?.asImageBitmap()

    /** The picture as a JPEG no longer than [CHART] on any side, the right way up. */
    private fun small(picture: Uri): ByteArray? = try {
        val bitmap = if (Build.VERSION.SDK_INT >= 28) decode(picture) else decodeOnOldPhones(picture)
        bitmap?.let { ByteArrayOutputStream().also { out -> it.compress(Bitmap.CompressFormat.JPEG, 80, out) }.toByteArray() }
    } catch (_: IOException) { null } catch (_: SecurityException) { null }

    @androidx.annotation.RequiresApi(28)
    private fun decode(picture: Uri) = ImageDecoder.decodeBitmap(ImageDecoder.createSource(activity.contentResolver, picture)) { decoder, info, _ ->
        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        val scale = CHART.toFloat() / maxOf(info.size.width, info.size.height)
        if (scale < 1) decoder.setTargetSize((info.size.width * scale).toInt().coerceAtLeast(1), (info.size.height * scale).toInt().coerceAtLeast(1))
    }

    private fun decodeOnOldPhones(picture: Uri): Bitmap? {
        fun <T> read(what: (java.io.InputStream) -> T): T? = activity.contentResolver.openInputStream(picture)?.use(what)
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        read { BitmapFactory.decodeStream(it, null, size) }
        val longest = maxOf(size.outWidth, size.outHeight)
        if (longest <= 0) return null
        // Halved while reading, so a large photo doesn't run out of memory, then brought to size.
        val rough = read { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = Integer.highestOneBit((longest / CHART).coerceAtLeast(1)) }) } ?: return null
        val turn = when (read { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }) { 3 -> 180f; 6 -> 90f; 8 -> 270f; else -> 0f }
        val scale = minOf(1f, CHART.toFloat() / maxOf(rough.width, rough.height))
        return Bitmap.createBitmap(rough, 0, 0, rough.width, rough.height, Matrix().apply { postScale(scale, scale); postRotate(turn) }, true)
    }

    override fun fills(what: Fill) = Modifier.semantics {
        contentType = when (what) { Fill.Name -> ContentType.Username + ContentType.EmailAddress; Fill.Email -> ContentType.EmailAddress; Fill.Password -> ContentType.Password; Fill.NewPassword -> ContentType.NewPassword }
    }

    @Composable override fun Back(enabled: Boolean, action: () -> Unit) = BackHandler(enabled, action)

    @Composable override fun night() = isSystemInDarkTheme()

    @Composable override fun Bars(darkPage: Boolean, darkPanel: Boolean) = SideEffect {
        WindowCompat.getInsetsController(activity.window, activity.window.decorView).run { isAppearanceLightStatusBars = !darkPage; isAppearanceLightNavigationBars = !darkPanel }
    }
}
