package com.asheesh8.tradejournal.rules

import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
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
internal val syncedJson = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
    explicitNulls = false
}

/** Writes the whole file or nothing, so a phone that dies halfway keeps the last good one. */
internal fun writeWhole(file: File, bytes: ByteArray) {
    val folder = file.parentFile!!
    if (!folder.isDirectory && !folder.mkdirs()) throw java.io.IOException("No folder $folder")
    val next = File(folder, "${file.name}.next")
    FileOutputStream(next).use {
        it.write(bytes)
        it.fd.sync()
    }
    Files.move(next.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
}

/** One thing the app remembers, in one file on this phone. Without a file it is only kept in memory. */
internal class SavedFile<T>(
    private val file: File?,
    private val serializer: KSerializer<T>,
    private val empty: () -> T,
) {
    /** The last change did not reach the phone's storage. */
    var failed = false
        private set

    /**
     * There was nothing to open, or this version couldn't read it. Being empty then says nothing about what was
     * deleted.
     */
    var hasNothingReadable = true
        private set

    var value: T = read()
        private set

    private fun read(): T {
        if (file == null || !file.exists()) return empty()
        val text =
            try {
                file.readText()
            } catch (_: java.io.IOException) {
                null
            }
        try {
            if (text != null) return json.decodeFromString(serializer, text).also { hasNothingReadable = false }
        } catch (_: IllegalArgumentException) {}
        // Never write over something this version cannot read.
        try {
            file.copyTo(File(file.parentFile, "${file.nameWithoutExtension}.unread-${System.currentTimeMillis()}.json"))
        } catch (_: Exception) {}
        return empty()
    }

    fun set(next: T) {
        if (next == value) return
        value = next
        save()
    }

    fun save() {
        if (file == null) return
        failed =
            try {
                writeWhole(file, json.encodeToString(serializer, value).toByteArray())
                false
            } catch (_: Exception) {
                true
            }
    }

    /** Also deletes the copies kept when it could not be read. */
    fun erase() {
        value = empty()
        failed = false
        file
            ?.parentFile
            ?.listFiles()
            ?.filter { it.name.startsWith(file.nameWithoutExtension) }
            ?.forEach { it.deleteRecursively() }
    }
}
