package com.rex.assistant

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.util.Base64
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.io.File

// Encrypted storage (Android Keystore) for the sign-in token, plus small safety checks.
object Secure {
    private const val FILE = "rex_secure"

    @Volatile var lastUnlock: Long = 0L
    @Volatile var lastActive: Long = 0L

    private fun create(ctx: Context): SharedPreferences {
        val key = MasterKey.Builder(ctx).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build()
        return EncryptedSharedPreferences.create(
            ctx, FILE, key,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    }

    private fun prefs(ctx: Context): SharedPreferences {
        return try {
            create(ctx)
        } catch (e: Exception) {
            ctx.deleteSharedPreferences(FILE)   // keystore key was lost: start clean (the user signs in again)
            create(ctx)
        }
    }

    fun token(ctx: Context): String? = prefs(ctx).getString("token", null)
    fun email(ctx: Context): String? = prefs(ctx).getString("email", null)
    fun isSignedIn(ctx: Context): Boolean = !token(ctx).isNullOrEmpty()

    fun setSession(ctx: Context, token: String, email: String) {
        prefs(ctx).edit().putString("token", token).putString("email", email).apply()
        val now = System.currentTimeMillis()
        lastUnlock = now
        lastActive = now
    }

    fun setProfile(ctx: Context, bytes: ByteArray) {
        prefs(ctx).edit().putString("voice", Base64.encodeToString(bytes, Base64.NO_WRAP)).apply()
    }

    fun profileBytes(ctx: Context): ByteArray? {
        val s = prefs(ctx).getString("voice", null) ?: return null
        return try {
            Base64.decode(s, Base64.NO_WRAP)
        } catch (e: Exception) {
            null
        }
    }

    fun clear(ctx: Context) {
        prefs(ctx).edit().clear().apply()
        lastUnlock = 0L
    }

    // A simple check. It cannot catch every rooted phone, but it warns on the common ones.
    fun isRooted(): Boolean {
        val tags = Build.TAGS
        if (tags != null && tags.contains("test-keys")) return true
        val paths = listOf(
            "/system/bin/su", "/system/xbin/su", "/sbin/su", "/system/app/Superuser.apk",
            "/data/local/xbin/su", "/data/local/bin/su", "/su/bin/su"
        )
        return paths.any { File(it).exists() }
    }
}
