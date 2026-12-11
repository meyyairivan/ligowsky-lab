package com.arthagnanam.ligowsky.trap_platform

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Small secrets (the accounts record of `DeviceAuthService`), the Android way: the Android Keystore holds keys, not
 * values, so each value is encrypted with AES-256-GCM under a Keystore key that can be used but never read out, and
 * the result is kept in the app's private files (`files/secrets/<key>.bin`: a 12-byte IV, then the ciphertext and its
 * tag). The folder is excluded from Android backup (gate A3 row 7), so nothing reaches another device; uninstalling
 * the app removes the key and the files (owner's decision, 20 Nov 2026). Swift: Keychain,
 * `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
 */
internal class KeystoreBox(private val context: Context) {
    private val alias = "ligowsky.secrets.v1"

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    private fun folder() = File(context.filesDir, "secrets").apply { mkdirs() }

    private fun file(key: String) = File(folder(), key.replace(Regex("[^A-Za-z0-9._-]"), "_") + ".bin")

    fun get(key: String): ByteArray? {
        val f = file(key)
        if (!f.isFile) return null
        val all = f.readBytes()
        require(all.size > IV) { "short" }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, all, 0, IV))
        return cipher.doFinal(all, IV, all.size - IV)
    }

    fun set(key: String, data: ByteArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val iv = cipher.iv
        require(iv.size == IV) { "iv" }
        val sealed = iv + cipher.doFinal(data)
        // write beside, then rename: a kill in the middle leaves the old value or the new one
        val f = file(key)
        val swap = File(f.path + ".new")
        swap.writeBytes(sealed)
        if (!swap.renameTo(f)) {
            f.delete()
            require(swap.renameTo(f)) { "rename" }
        }
    }

    fun remove(key: String) {
        file(key).delete()
    }

    private companion object {
        const val IV = 12
    }
}
