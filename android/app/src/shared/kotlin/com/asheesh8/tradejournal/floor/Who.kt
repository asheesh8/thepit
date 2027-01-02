package com.asheesh8.tradejournal.floor

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.asheesh8.tradejournal.shared.Ink
import com.asheesh8.tradejournal.shared.Label
import com.asheesh8.tradejournal.shared.LocalSurface
import com.asheesh8.tradejournal.shared.OneLine
import com.asheesh8.tradejournal.shared.fixed

/** A face, a name, and a line about them. */
@Composable
fun Who(name: String, photo: String?, about: String) =
    Row(Modifier.fillMaxWidth().padding(14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Photo(name, photo, 64.dp)
        Column(Modifier.weight(1f)) {
            OneLine(name, 24.dp.fixed, tracking = -0.02f)
            if (about.isNotEmpty()) Ink(LocalSurface.current.soft) { Label(about, 16, lines = 5) }
        }
    }

fun about(bio: String, markets: List<String>) =
    listOfNotNull(bio.ifEmpty { null }, if (markets.isEmpty()) null else "Trades ${markets.listed()}.")
        .joinToString(" ")
