package com.asheesh8.tradejournal

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import com.asheesh8.tradejournal.rules.Secrets
import com.asheesh8.tradejournal.rules.Server
import com.asheesh8.tradejournal.rules.json
import java.io.File
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.ProviderException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Keeps the sign-in locked with a key that never leaves the phone's own key store. It is left out of every backup. */
class PhoneSecrets(context: Context) : Secrets {
    private val file = File(context.noBackupFilesDir, "session")

    private fun key(): SecretKey {
        val keys = KeyStore.getInstance(STORE).apply { load(null) }
        (keys.getKey(NAME, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).apply {
            init(KeyGenParameterSpec.Builder(NAME, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build())
        }.generateKey()
    }

    /** A sign-in that can't be unlocked is as good as none: the trader signs in again. */
    override fun read(): Server.Session? = attempt {
        if (!file.exists()) return null
        val bytes = file.readBytes()
        val cipher = Cipher.getInstance(FORM).apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, IV)) }
        json.decodeFromString(Server.Session.serializer(), cipher.doFinal(bytes, IV, bytes.size - IV).decodeToString())
    }

    override fun save(session: Server.Session?): Boolean {
        if (session == null) { file.delete(); return true }
        return attempt {
            val cipher = Cipher.getInstance(FORM).apply { init(Cipher.ENCRYPT_MODE, key()) }
            val next = File(file.path + ".next")
            next.writeBytes(cipher.iv + cipher.doFinal(json.encodeToString(Server.Session.serializer(), session).toByteArray()))
            next.renameTo(file)
        } ?: false
    }

    private inline fun <T> attempt(what: () -> T): T? =
        try { what() } catch (_: GeneralSecurityException) { null } catch (_: ProviderException) { null } catch (_: IOException) { null } catch (_: IllegalArgumentException) { null }

    private companion object { const val STORE = "AndroidKeyStore"; const val NAME = "session"; const val FORM = "AES/GCM/NoPadding"; const val IV = 12 }
}
