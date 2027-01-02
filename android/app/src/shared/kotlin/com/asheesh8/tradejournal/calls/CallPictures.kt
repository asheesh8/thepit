package com.asheesh8.tradejournal.calls

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.asheesh8.tradejournal.data.calls.CallMedia

/** A camera or a screen in a call, which draws itself on the page. */
interface CallPicture {
    /** Whose it is, or null when it is mine. */
    val person: String?
    val isScreen: Boolean

    /** Its width for a height of one. */
    val shape: Float

    /** A face fills its place and loses its edges. A screen is always shown whole. */
    @Composable fun Draw(modifier: Modifier)
}

/** The voices and pictures of a call, with what the page needs to show them. */
interface ShownMedia : CallMedia {
    /** What the others show, newest last. */
    val pictures: List<CallPicture>

    /** What my own camera sees. */
    val mine: CallPicture?

    /** From the front camera to the back one, or the other way around. */
    fun turnCameraAround()
}
