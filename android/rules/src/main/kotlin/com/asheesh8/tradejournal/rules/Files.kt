package com.asheesh8.tradejournal.rules

import kotlinx.serialization.KSerializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.time.Instant

/** Times are written as "2027-01-01T15:07:00Z". */
object Time : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("Time", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder): Instant = Instant.parse(decoder.decodeString())
}

val json = Json { ignoreUnknownKeys = true; prettyPrint = false }

/** Writes the whole file or nothing, so a phone that dies halfway keeps the last good one. */
internal fun writeWhole(file: File, bytes: ByteArray) {
    val folder = file.parentFile!!
    if (!folder.isDirectory && !folder.mkdirs()) throw java.io.IOException("No folder $folder")
    val next = File(folder, "${file.name}.next")
    FileOutputStream(next).use { it.write(bytes); it.fd.sync() }
    Files.move(next.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
}

/** One thing the app remembers, in one file on this phone. Without a file it is only kept in memory. */
internal class Kept<T>(private val file: File?, private val serializer: KSerializer<T>, private val empty: () -> T) {
    /** The last change did not reach the phone's storage. */
    var failed = false
        private set
    var value: T = read()
        private set

    private fun read(): T {
        if (file == null || !file.exists()) return empty()
        val text = try { file.readText() } catch (_: java.io.IOException) { null }
        try { if (text != null) return json.decodeFromString(serializer, text) } catch (_: IllegalArgumentException) {}
        // Never write over something this version cannot read.
        try { file.copyTo(File(file.parentFile, "${file.nameWithoutExtension}.unread-${System.currentTimeMillis()}.json")) } catch (_: Exception) {}
        return empty()
    }

    fun set(next: T) {
        if (next == value) return
        value = next
        save()
    }

    fun save() {
        if (file == null) return
        failed = try { writeWhole(file, json.encodeToString(serializer, value).toByteArray()); false } catch (_: Exception) { true }
    }

    /** Also deletes the copies kept when it could not be read. */
    fun erase() {
        value = empty()
        failed = false
        file?.parentFile?.listFiles()?.filter { it.name.startsWith(file.nameWithoutExtension) }?.forEach { it.deleteRecursively() }
    }
}
