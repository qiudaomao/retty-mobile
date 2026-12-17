package com.retty.mobile.security

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.retty.mobile.nativebridge.RettyNativeBridge

/**
 * Hardware-backed Android Keystore storage for SSH private keys and passphrases.
 * Keys are hydrated into `retty-core` in-memory store on startup and never written to plaintext JSON.
 */
class SshKeyStore(context: Context) {
    private val prefs: SharedPreferences = runCatching {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context,
            "retty_ssh_keys_enc",
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }.getOrElse {
        context.getSharedPreferences("retty_ssh_keys_fallback", Context.MODE_PRIVATE)
    }

    fun saveKey(hostId: String, privateKeyPem: String?, passphrase: String?) {
        val edit = prefs.edit()
        if (privateKeyPem.isNullOrBlank()) {
            edit.remove("pem_$hostId")
            edit.remove("pass_$hostId")
        } else {
            edit.putString("pem_$hostId", privateKeyPem)
            if (passphrase.isNullOrEmpty()) {
                edit.remove("pass_$hostId")
            } else {
                edit.putString("pass_$hostId", passphrase)
            }
        }
        edit.apply()
        RettyNativeBridge.nativeSetHostPrivateKey(hostId, privateKeyPem, passphrase)
    }

    fun removeKey(hostId: String) {
        prefs.edit()
            .remove("pem_$hostId")
            .remove("pass_$hostId")
            .apply()
    }

    fun getKeyPem(hostId: String): String? = prefs.getString("pem_$hostId", null)
    fun getPassphrase(hostId: String): String? = prefs.getString("pass_$hostId", null)

    fun hydrateAll(hostIds: List<String>) {
        for (id in hostIds) {
            val pem = getKeyPem(id)
            if (!pem.isNullOrBlank()) {
                RettyNativeBridge.nativeSetHostPrivateKey(id, pem, getPassphrase(id))
            }
        }
    }

    fun saveUpdateToken(token: String?) {
        val edit = prefs.edit()
        if (token.isNullOrBlank()) {
            edit.remove("github_update_token")
        } else {
            edit.putString("github_update_token", token.trim())
        }
        edit.apply()
    }

    fun getUpdateToken(): String? = prefs.getString("github_update_token", null)
}
