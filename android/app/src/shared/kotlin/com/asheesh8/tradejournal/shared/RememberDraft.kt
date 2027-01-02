package com.asheesh8.tradejournal.shared

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.asheesh8.tradejournal.rules.json
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.serializer

/** Half-finished answers, kept if Android closes the app in the background. */
@Composable
fun <T> rememberDraft(serializer: KSerializer<T>, vararg keys: Any?, first: () -> T): MutableState<T> =
    rememberSaveable(
        inputs = keys,
        saver =
            Saver(
                { json.encodeToString(serializer, it.value) },
                { saved ->
                    mutableStateOf(
                        try {
                            json.decodeFromString(serializer, saved)
                        } catch (_: IllegalArgumentException) {
                            first()
                        }
                    )
                },
            ),
    ) {
        mutableStateOf(first())
    }
