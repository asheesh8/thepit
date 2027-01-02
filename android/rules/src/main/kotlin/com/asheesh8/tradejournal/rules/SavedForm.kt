package com.asheesh8.tradejournal.rules

import java.time.DateTimeException
import java.time.Instant
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonEncoder

/**
 * Times are kept as "2027-01-01T15:07:00Z". In the trader's account they are whole milliseconds, the same as the iPhone
 * app writes.
 */
object Time : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("Time", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) =
        if (encoder is JsonEncoder && encoder.json === syncedJson) encoder.encodeLong(value.toEpochMilli())
        else encoder.encodeString(value.toString())

    override fun deserialize(decoder: Decoder): Instant =
        try {
            if (decoder is JsonDecoder && decoder.json === syncedJson) Instant.ofEpochMilli(decoder.decodeLong())
            else Instant.parse(decoder.decodeString())
        } catch (wrong: DateTimeException) {
            throw SerializationException("Not a time", wrong)
        }
}

/**
 * Everything is written down, also what matches a default. A trade's default day is today, and today is another day
 * tomorrow.
 */
val json = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
}

/**
 * For what goes to the trader's account. The iPhone app expects every field that is never empty, and no field that is.
 */
val syncedJson = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
    explicitNulls = false
}
