package com.asheesh8.tradejournal.rules

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/** What can be added to a trade afterwards. Logging never asks for it. */
@Serializable
data class TradeDetails(
    @Serializable(Price::class) val entry: Double? = null,
    @Serializable(Price::class) val exit: Double? = null,
    /** Dollars at risk when the trade went on. */
    val risk: Int? = null,
) {
    val isEmpty
        get() = this == TradeDetails()

    /** "21,450.25 to 21,431" */
    val prices: String?
        get() =
            when {
                entry != null && exit != null -> "${entry.price} to ${exit.price}"
                entry != null -> "in at ${entry.price}"
                exit != null -> "out at ${exit.price}"
                else -> null
            }
}

/** Writes 21431, not 21431.0, the same letters as the iPhone app. */
private object Price : KSerializer<Double> {
    override val descriptor = PrimitiveSerialDescriptor("Price", PrimitiveKind.DOUBLE)

    override fun serialize(encoder: Encoder, value: Double) =
        if (value % 1 == 0.0) encoder.encodeLong(value.toLong()) else encoder.encodeDouble(value)

    override fun deserialize(decoder: Decoder) = decoder.decodeDouble()
}

/** What it made for every dollar risked. Losing exactly the risk is -1. */
val Trade.multiple: Double?
    get() = details?.risk?.takeIf { it > 0 }?.let { result.toDouble() / it }

/** "21,450.25", without zeros nobody typed. */
val Double.price: String
    get() = DecimalFormat("#,##0.#####", DecimalFormatSymbols(Locale.US)).format(this)

/** Reads a typed price. Some keyboards have a comma where others have a point. Null when it isn't one. */
fun readPrice(typed: String): Double? = readPoint(typed).toDoubleOrNull()?.takeIf { it > 0 }

/** A comma only groups digits in "21,450.25" and "21,450". In "21450,25" it stands for the point. */
private fun readPoint(typed: String): String {
    val parts = typed.split(",")
    val isGrouping = "." in typed || parts.drop(1).all { it.length == 3 }
    return parts.joinToString(if (isGrouping) "" else ".")
}
