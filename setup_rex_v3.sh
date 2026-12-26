#!/usr/bin/env bash
# Rex Assistant v3 (native Android): writes the whole project into the current folder.
# Run it at the root of your GitHub repo (in a Codespace terminal):   bash setup_rex_v3.sh
set -e
echo "==> Writing Rex project files..."
mkdir -p ".github/workflows"
cat > ".github/workflows/build.yml" << '__REX_EOF__'
name: Build Rex APK

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: write

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "17"

      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: "8.9"

      - name: Build release APK
        env:
          PICOVOICE_ACCESS_KEY: ${{ secrets.PICOVOICE_ACCESS_KEY }}
          REX_API_URL: ${{ secrets.REX_API_URL }}
        run: gradle :app:assembleRelease --no-daemon --stacktrace

      - name: Name the APK
        run: cp app/build/outputs/apk/release/app-release.apk rex.apk

      - uses: actions/upload-artifact@v4
        with:
          name: rex-apk
          path: rex.apk

      - name: Publish under Releases
        uses: softprops/action-gh-release@v2
        with:
          tag_name: build-${{ github.run_number }}
          name: Rex build ${{ github.run_number }}
          files: rex.apk
          make_latest: true
__REX_EOF__
cat > ".gitignore" << '__REX_EOF__'
.gradle/
build/
local.properties
*.iml
.idea/
__REX_EOF__
cat > "README.md" << '__REX_EOF__'
# Rex Assistant

A voice assistant for Android (Stage 1): tap to talk in English, Telugu, Hindi, Malayalam and Tamil.
Open apps, call, alarms, timers, flashlight, volume, word meanings, renamable agent, and your own shortcuts.

The APK is built in the cloud by GitHub Actions. Open the **Releases** page and download `rex.apk`.
__REX_EOF__
mkdir -p "app"
cat > "app/build.gradle.kts" << '__REX_EOF__'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val runNumber = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
val pvKey = System.getenv("PICOVOICE_ACCESS_KEY")?.takeIf { it.isNotBlank() } ?: ""
val apiUrl = System.getenv("REX_API_URL")?.takeIf { it.isNotBlank() } ?: "https://omnitool-api.onrender.com"

android {
    namespace = "com.rex.assistant"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.rex.assistant"
        minSdk = 26
        targetSdk = 34
        versionCode = runNumber
        versionName = "1.0.$runNumber"
        buildConfigField("String", "PV_KEY", "\"$pvKey\"")
        buildConfigField("String", "API_URL", "\"$apiUrl\"")
    }

    signingConfigs {
        create("personal") {
            storeFile = file("../personal.keystore")
            storePassword = "rexpersonal"
            keyAlias = "rex"
            keyPassword = "rexpersonal"
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("personal")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.mlkit:translate:17.0.3")
    implementation("ai.picovoice:porcupine-android:4.0.2")
    implementation("ai.picovoice:eagle-android:3.+")
    implementation("androidx.biometric:biometric:1.1.0")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
}
__REX_EOF__
mkdir -p "app"
cat > "app/proguard-rules.pro" << '__REX_EOF__'

__REX_EOF__
mkdir -p "app/src/main"
cat > "app/src/main/AndroidManifest.xml" << '__REX_EOF__'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.READ_CONTACTS" />
    <uses-permission android:name="android.permission.CALL_PHONE" />
    <uses-permission android:name="com.android.alarm.permission.SET_ALARM" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.USE_BIOMETRIC" />

    <queries>
        <intent>
            <action android:name="android.intent.action.MAIN" />
            <category android:name="android.intent.category.LAUNCHER" />
        </intent>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE" />
        </intent>
    </queries>

    <application
        android:allowBackup="false"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:networkSecurityConfig="@xml/network_security_config"
        android:supportsRtl="true"
        android:theme="@style/AppTheme">

        <activity
            android:name=".GateActivity"
            android:exported="true"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <activity
            android:name=".MainActivity"
            android:exported="false"
            android:launchMode="singleTask"
            android:windowSoftInputMode="adjustResize" />

        <service
            android:name=".WakeService"
            android:exported="false"
            android:foregroundServiceType="microphone" />
    </application>
</manifest>
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Apps.kt" << '__REX_EOF__'
package com.rex.assistant

import android.content.Context
import android.content.Intent
import java.util.Locale

data class AppInfo(val label: String, val pkg: String)

object Apps {
    fun installed(ctx: Context): List<AppInfo> {
        val pm = ctx.packageManager
        val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(i, 0)
            .map { AppInfo(it.loadLabel(pm).toString(), it.activityInfo.packageName) }
            .filter { it.pkg != ctx.packageName }
            .distinctBy { it.pkg }
    }

    // Finds the installed app that the spoken text refers to
    fun find(ctx: Context, text: String): AppInfo? {
        val t = text.lowercase(Locale.ROOT)
        val apps = installed(ctx)
        var best: AppInfo? = null
        var bestLen = 0
        for (a in apps) {
            val label = a.label.lowercase(Locale.ROOT)
            val keys = mutableListOf(label)
            for ((kw, aliases) in Phrases.ALIASES) {
                if (label.contains(kw)) keys.addAll(aliases)
            }
            for (k in keys) {
                if (k.length >= 3 && t.contains(k) && k.length > bestLen) {
                    best = a
                    bestLen = k.length
                }
            }
        }
        if (best != null) return best

        // looser match on the leftover words
        val words = t.split(" ").filter { w ->
            w.isNotEmpty() && w !in Phrases.FILLERS && Phrases.OPEN.none { w.contains(it) }
        }
        if (words.isEmpty()) return null
        val q = words.joinToString(" ")
        for (a in apps) {
            val label = a.label.lowercase(Locale.ROOT)
            if (q.length >= 3 && label.contains(q)) return a
            val labelWords = label.split(" ").filter { it.length >= 4 }
            if (words.any { it in labelWords }) return a
        }
        return null
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Commands.kt" << '__REX_EOF__'
package com.rex.assistant

import java.util.Locale

sealed class Cmd {
    data class Open(val text: String, val explicit: Boolean) : Cmd()
    data class Call(val who: String) : Cmd()
    data class Alarm(val hour: Int, val minute: Int) : Cmd()
    data class Timer(val seconds: Int) : Cmd()
    data class Torch(val on: Boolean) : Cmd()
    data class Volume(val dir: Int) : Cmd()          // 1 up, -1 down, 0 mute, 99 unknown
    data class Meaning(val word: String, val target: String?) : Cmd()
    data class RunShortcut(val s: Shortcut) : Cmd()
    object Unknown : Cmd()
}

object Parser {
    fun norm(s: String): String =
        s.lowercase(Locale.ROOT)
            .replace(Regex("[,!?;\"()\\[\\]{}।॥]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()

    private fun any(t: String, words: List<String>): Boolean = words.any { t.contains(it) }
    private fun tokens(t: String): List<String> = t.split(" ").filter { it.isNotEmpty() }
    private fun hasToken(t: String, vararg w: String): Boolean = tokens(t).any { it in w }

    fun parse(raw: String, agent: String, shortcuts: List<Shortcut>): Cmd {
        var t = norm(raw)
        val a = agent.lowercase(Locale.ROOT)
        for (p in listOf("hey $a", "hi $a", "ok $a", "okay $a", a)) {
            if (t == p) return Cmd.Unknown
            if (t.startsWith("$p ")) {
                t = t.removePrefix("$p ").trim()
                break
            }
        }
        if (t.isEmpty()) return Cmd.Unknown

        // 1. your own shortcuts always win
        for (s in shortcuts) {
            val p = norm(s.phrase)
            if (p.isNotEmpty() && (t == p || t.contains(p))) return Cmd.RunShortcut(s)
        }

        // 2. meaning / translation of a word
        if (any(t, Phrases.MEANING)) {
            var target: String? = null
            val keep = mutableListOf<String>()
            for (tok in tokens(t)) {
                val hit = Langs.nameStems.entries.firstOrNull { e -> e.value.any { tok.contains(it) } }
                if (hit != null) { target = hit.key; continue }
                if (tok in Phrases.FILLERS) continue
                if (Phrases.MEANING.any { tok.contains(it) }) continue
                keep.add(tok)
            }
            return Cmd.Meaning(keep.joinToString(" "), target)
        }

        // 3. timer, 4. alarm
        if (any(t, Phrases.TIMER)) return Cmd.Timer(parseSeconds(t))
        if (any(t, Phrases.ALARM)) {
            val hm = parseTime(t)
            return if (hm == null) Cmd.Alarm(-1, 0) else Cmd.Alarm(hm.first, hm.second)
        }

        // 5. flashlight
        if (any(t, Phrases.TORCH)) {
            val off = tokens(t).any { tok -> Phrases.OFF.any { tok == it || (it.length > 3 && tok.contains(it)) } }
            return Cmd.Torch(!off)
        }

        // 6. volume
        if (any(t, Phrases.VOLUME) || any(t, Phrases.MUTE)) {
            val dir = when {
                any(t, Phrases.MUTE) -> 0
                tokens(t).any { it in Phrases.UP || Phrases.UP.any { u -> u.length > 3 && it.contains(u) } } -> 1
                tokens(t).any { it in Phrases.DOWN || Phrases.DOWN.any { d -> d.length > 3 && it.contains(d) } } -> -1
                else -> 99
            }
            return Cmd.Volume(dir)
        }

        // 7. call, 8. open an app
        val hasOpen = any(t, Phrases.OPEN)
        val hasCall = any(t, Phrases.CALL_STRONG) || (any(t, Phrases.CALL_WEAK) && !hasOpen)
        if (hasCall) {
            val who = tokens(t).filter { tok ->
                tok !in Phrases.FILLERS &&
                    Phrases.CALL_STRONG.none { tok.contains(it) } &&
                    Phrases.CALL_WEAK.none { tok.contains(it) } &&
                    Phrases.OPEN.none { tok.contains(it) }
            }.joinToString(" ")
            return Cmd.Call(who)
        }
        if (hasOpen) return Cmd.Open(t, true)

        // 9. just an app name on its own
        return Cmd.Open(t, false)
    }

    // "7:30", "7 30 pm", "6 am", "evening 6"...  -> hour, minute (24h)
    fun parseTime(t: String): Pair<Int, Int>? {
        var h = -1
        var m = 0
        val hm = Regex("(\\d{1,2})\\s*[:.]\\s*(\\d{2})").find(t)
        if (hm != null) {
            h = hm.groupValues[1].toInt(); m = hm.groupValues[2].toInt()
        } else {
            val ampm = Regex("(\\d{1,2})\\s*(am|pm|a\\.m|p\\.m)").find(t)
            val plain = Regex("(?<![\\d:.])(\\d{1,2})(?![\\d:.])").find(t)
            val first = ampm ?: plain ?: return null
            h = first.groupValues[1].toInt()
        }
        val pm = hasToken(t, "pm") || Regex("\\d\\s*(pm|p\\.m)").containsMatchIn(t) || any(t, Phrases.PM)
        val am = hasToken(t, "am") || Regex("\\d\\s*(am|a\\.m)").containsMatchIn(t) || any(t, Phrases.AM)
        if (pm && h in 1..11) h += 12
        if (am && !pm && h == 12) h = 0
        if (h !in 0..23 || m !in 0..59) return null
        return Pair(h, m)
    }

    // "5 minutes", "1 hour 30 minutes", "30 seconds"  -> seconds
    fun parseSeconds(t: String): Int {
        var total = 0
        for (m in Regex("(\\d+)\\s*([^\\d\\s]+)").findAll(t)) {
            val n = m.groupValues[1].toInt()
            val u = m.groupValues[2]
            total += when {
                Phrases.HOUR.any { u.contains(it) } -> n * 3600
                Phrases.MIN.any { u.contains(it) } -> n * 60
                Phrases.SEC.any { u.contains(it) } -> n
                else -> 0
            }
        }
        return total
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/GateActivity.kt" << '__REX_EOF__'
package com.rex.assistant

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Debug
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.CheckBox
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import org.json.JSONObject
import java.util.Locale

// The front door: safety notice, terms, then sign-in with Gmail + password + one-time code.
class GateActivity : AppCompatActivity() {

    private lateinit var prefs: Prefs
    private var mode = "login"        // login | signup | reset
    private var codeSent = false
    private var busy = false
    private var emailText = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        prefs = Prefs(this)
        if (Debug.isDebuggerConnected()) {
            finish()
            return
        }
        route()
    }

    private fun route() {
        if (!prefs.termsAccepted) {
            showTerms()
        } else if (!Secure.isSignedIn(this)) {
            showAuth()
        } else {
            startActivity(Intent(this, MainActivity::class.java))
            finish()
        }
    }

    // Builds a scrolling page with the logo on top and the credit at the bottom-left
    private fun page(build: (LinearLayout) -> Unit) {
        val sv = ScrollView(this)
        sv.setBackgroundColor(Ui.BG)
        sv.isFillViewport = true
        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        col.setPadding(Ui.dp(this, 22), Ui.dp(this, 36), Ui.dp(this, 22), Ui.dp(this, 14))
        val logoLp = LinearLayout.LayoutParams(Ui.dp(this, 96), Ui.dp(this, 96))
        logoLp.gravity = Gravity.CENTER_HORIZONTAL
        col.addView(Ui.logo(this, 96), logoLp)
        build(col)
        val spacer = View(this)
        col.addView(spacer, LinearLayout.LayoutParams(1, 0, 1f))
        val dev = Ui.devCredit(this)
        val devLp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        devLp.topMargin = Ui.dp(this, 20)
        col.addView(dev, devLp)
        sv.addView(col, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        setContentView(sv)
    }

    private fun heading(s: String): TextView {
        val t = Ui.label(this, s, 24f, Color.WHITE, true)
        t.gravity = Gravity.CENTER
        return t
    }

    private fun card(text: String): TextView {
        val t = Ui.label(this, text, 14f, Color.WHITE)
        t.setPadding(Ui.dp(this, 14), Ui.dp(this, 12), Ui.dp(this, 14), Ui.dp(this, 12))
        t.background = Ui.round(Ui.CARD, Ui.dp(this, 14).toFloat())
        return t
    }

    // ---------------------------------------------------------------- notice + terms

    private fun showTerms() {
        page { col ->
            col.addView(heading("Welcome to Rex"), Ui.params(this, 12))
            col.addView(card(Legal.NOTICE), Ui.params(this, 16))
            col.addView(card(Legal.TERMS), Ui.params(this, 14))
            val box = CheckBox(this)
            box.text = "I have read and accept the Terms and Conditions"
            box.setTextColor(Color.WHITE)
            col.addView(box, Ui.params(this, 14))
            val btn = Ui.button(this, "Continue") {
                if (!box.isChecked) {
                    Toast.makeText(this, "Please tick the box to continue.", Toast.LENGTH_SHORT).show()
                } else {
                    prefs.termsAccepted = true
                    route()
                }
            }
            btn.alpha = 0.5f
            box.setOnCheckedChangeListener { _, checked -> btn.alpha = if (checked) 1f else 0.5f }
            col.addView(btn, Ui.params(this, 12))
        }
    }

    // ---------------------------------------------------------------- sign in

    private fun validEmail(e: String): Boolean =
        Regex("^[a-z0-9._%+-]+@(gmail|googlemail)\\.com$").matches(e.trim().lowercase(Locale.ROOT))

    private fun validPassword(p: String): Boolean =
        p.length >= 8 && p.any { it.isLetter() } && p.any { it.isDigit() }

    private fun showAuth() {
        page { col ->
            col.addView(heading("Sign in to Rex"), Ui.params(this, 12))

            val tabs = LinearLayout(this)
            tabs.orientation = LinearLayout.HORIZONTAL
            for ((m, title) in listOf("login" to "Log in", "signup" to "Create account")) {
                val selected = mode == m
                val t = Ui.label(this, title, 15f, if (selected) Ui.INK else Color.WHITE, true)
                t.gravity = Gravity.CENTER
                t.setPadding(0, Ui.dp(this, 11), 0, Ui.dp(this, 11))
                t.background = Ui.round(if (selected) Ui.GOLD else Ui.CARD, Ui.dp(this, 20).toFloat())
                t.setOnClickListener {
                    mode = m
                    codeSent = false
                    showAuth()
                }
                val lp = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                lp.marginEnd = Ui.dp(this, 6)
                tabs.addView(t, lp)
            }
            col.addView(tabs, Ui.params(this, 18))

            val status = Ui.label(this, "", 14f, Color.parseColor("#F2B8B5"))
            val email = Ui.input(this, "Gmail address", 1)
            email.setText(emailText)
            email.isEnabled = !codeSent
            col.addView(email, Ui.params(this, 14))

            if (mode == "login") {
                val pw = Ui.input(this, "Password", 2)
                col.addView(pw, Ui.params(this, 10))
                col.addView(Ui.button(this, "Log in") { submitLogin(email, pw, status) }, Ui.params(this, 14))
                val forgot = Ui.label(this, "Forgot password?", 14f, Ui.GOLD)
                forgot.setPadding(0, Ui.dp(this, 14), 0, 0)
                forgot.setOnClickListener {
                    mode = "reset"
                    codeSent = false
                    showAuth()
                }
                col.addView(forgot)
            } else if (!codeSent) {
                val info = if (mode == "reset") "We will email a 6-digit code to this Gmail so you can choose a new password."
                else "We will email a 6-digit code to this Gmail to check that it is yours."
                col.addView(Ui.label(this, info, 13f, Ui.MUTED), Ui.params(this, 10))
                col.addView(Ui.button(this, "Send code") { sendCode(email, status) }, Ui.params(this, 12))
            } else {
                val code = Ui.input(this, "6-digit code", 3)
                val pw = Ui.input(this, "New password (8+ characters, letters and numbers)", 2)
                val pw2 = Ui.input(this, "Repeat password", 2)
                col.addView(code, Ui.params(this, 10))
                col.addView(pw, Ui.params(this, 10))
                col.addView(pw2, Ui.params(this, 10))
                val go = if (mode == "reset") "Reset password" else "Create account"
                col.addView(Ui.button(this, go) { submitRegister(email, code, pw, pw2, status) }, Ui.params(this, 14))
                val change = Ui.label(this, "Use a different Gmail", 14f, Ui.GOLD)
                change.setPadding(0, Ui.dp(this, 14), 0, 0)
                change.setOnClickListener {
                    codeSent = false
                    showAuth()
                }
                col.addView(change)
            }
            col.addView(status, Ui.params(this, 12))
        }
    }

    private fun error(status: TextView, msg: String) {
        status.setTextColor(Color.parseColor("#F2B8B5"))
        status.text = msg
    }

    private fun working(status: TextView, msg: String) {
        status.setTextColor(Ui.MUTED)
        status.text = msg
    }

    private fun sendCode(email: EditText, status: TextView) {
        val e = email.text.toString().trim().lowercase(Locale.ROOT)
        if (!validEmail(e)) {
            error(status, "Please enter a valid Gmail address, like name@gmail.com.")
            return
        }
        if (busy) return
        busy = true
        working(status, "Sending the code… the first time can take up to a minute.")
        val body = JSONObject().put("email", e).put("purpose", if (mode == "reset") "reset" else "register")
        Net.post("/api/rex/otp", body) { code, json ->
            busy = false
            if (code in 200..299) {
                emailText = e
                codeSent = true
                showAuth()
                Toast.makeText(this, "Code sent. Check your Gmail (and Spam).", Toast.LENGTH_LONG).show()
            } else {
                error(status, Net.message(code, json))
            }
        }
    }

    private fun submitRegister(email: EditText, code: EditText, pw: EditText, pw2: EditText, status: TextView) {
        val e = email.text.toString().trim().lowercase(Locale.ROOT)
        val c = code.text.toString().trim()
        val p = pw.text.toString()
        if (c.length != 6) {
            error(status, "Enter the 6-digit code from your email.")
            return
        }
        if (!validPassword(p)) {
            error(status, "Password needs at least 8 characters, with a letter and a number.")
            return
        }
        if (p != pw2.text.toString()) {
            error(status, "The two passwords do not match.")
            return
        }
        if (busy) return
        busy = true
        working(status, "Checking…")
        val path = if (mode == "reset") "/api/rex/reset" else "/api/rex/register"
        val body = JSONObject().put("email", e).put("code", c).put("password", p)
        Net.post(path, body) { httpCode, json ->
            busy = false
            finishLogin(httpCode, json, e, status)
        }
    }

    private fun submitLogin(email: EditText, pw: EditText, status: TextView) {
        val e = email.text.toString().trim().lowercase(Locale.ROOT)
        val p = pw.text.toString()
        if (!validEmail(e) || p.isEmpty()) {
            error(status, "Enter your Gmail address and password.")
            return
        }
        if (busy) return
        busy = true
        working(status, "Logging in… the first time can take up to a minute.")
        val body = JSONObject().put("email", e).put("password", p)
        Net.post("/api/rex/login", body) { httpCode, json ->
            busy = false
            finishLogin(httpCode, json, e, status)
        }
    }

    private fun finishLogin(httpCode: Int, json: JSONObject?, email: String, status: TextView) {
        val token = if (httpCode in 200..299) json?.optString("token", "") ?: "" else ""
        if (token.isEmpty()) {
            error(status, Net.message(httpCode, json))
            return
        }
        Secure.setSession(this, token, email)
        route()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Langs.kt" << '__REX_EOF__'
package com.rex.assistant

import com.google.mlkit.nl.translate.TranslateLanguage
import java.util.Locale

data class Lang(
    val code: String,
    val tag: String,
    val label: String,
    val locale: Locale,
    val kit: String?
)

object Langs {
    val all = listOf(
        Lang("en", "en-IN", "English", Locale("en", "IN"), TranslateLanguage.ENGLISH),
        Lang("te", "te-IN", "తెలుగు", Locale("te", "IN"), TranslateLanguage.TELUGU),
        Lang("hi", "hi-IN", "हिन्दी", Locale("hi", "IN"), TranslateLanguage.HINDI),
        Lang("ml", "ml-IN", "മലയാളം", Locale("ml", "IN"), null),
        Lang("ta", "ta-IN", "தமிழ்", Locale("ta", "IN"), TranslateLanguage.TAMIL)
    )

    fun byCode(c: String): Lang = all.firstOrNull { it.code == c } ?: all[0]

    // Pieces of each language's NAME as spoken in every supported script
    val nameStems: Map<String, List<String>> = mapOf(
        "en" to listOf("english", "ఇంగ్లీ", "अंग्रेज", "इंग्लिश", "ഇംഗ്ലീഷ", "ஆங்கில", "இங்கிலீ", "இங்கிலிஷ"),
        "te" to listOf("telugu", "తెలుగు", "तेलुगु", "तेलुगू", "തെലുങ്ക", "தெலுங்"),
        "hi" to listOf("hindi", "హిందీ", "हिंदी", "हिन्दी", "ഹിന്ദി", "இந்தி", "ஹிந்தி"),
        "ml" to listOf("malayalam", "మలయాళ", "मलयालम", "മലയാള", "மலையாள"),
        "ta" to listOf("tamil", "తమిళ", "तमिल", "തമിഴ", "தமிழ")
    )

    // Which language is a word written in? (by its script)
    fun scriptOf(word: String): String {
        for (ch in word) {
            val c = ch.code
            if (c in 0x0C00..0x0C7F) return "te"
            if (c in 0x0900..0x097F) return "hi"
            if (c in 0x0B80..0x0BFF) return "ta"
            if (c in 0x0D00..0x0D7F) return "ml"
        }
        return "en"
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Legal.kt" << '__REX_EOF__'
package com.rex.assistant

object Legal {
    const val NOTICE = """Please read this first

Rex is a new app. It was developed and tested only recently, so it can make mistakes.

• It may mishear you, especially in noise, with strong accents, or when it is offline.
• It may open the wrong app, pick the wrong contact, or set the wrong time. Always check calls, alarms and anything important before you rely on them.
• Do not use Rex for emergencies. To call emergency services, use your phone's dialer directly.
• "Hey Rex" listening uses battery and may not work on every phone, or while the phone is locked.
• Features may change, break or be removed while we improve the app.

By continuing you confirm that you understand this."""

    const val TERMS = """TERMS AND CONDITIONS

Last updated: December 2026

1. About Rex
Rex is a voice assistant app for Android that opens apps, starts calls, sets alarms and timers, translates words and runs your own shortcuts. It is provided by its developer ("Rex", "we", "us").

2. Accepting these terms
By installing or using Rex you agree to these terms. If you do not agree, please uninstall the app.

3. Early-stage software
Rex is new and is provided "as is" and "as available", without promises that it will be error-free, always available or suitable for your purpose. Speech recognition and translation can be wrong.

4. Your account
You sign in with a Gmail address, a password and a one-time code sent to that address. Keep your password and codes private. You are responsible for everything done through your account and your phone. Tell us at once if you think someone else has access.

5. Permissions
Rex asks for permissions only for the features you use: microphone (to hear commands), contacts (to find a number to call), phone (to place a call after you confirm), alarms, notifications (for the "Hey Rex" listening notice), and "display over other apps" (so Rex can open itself after you say its name). You can remove any permission in your phone's settings; the related feature will stop working.

6. Voice, privacy and data
• "Hey Rex" detection runs on your phone. Audio is not sent to us.
• If you turn on voice lock, a voice profile made from your recording is stored, encrypted, on your phone only. It is never uploaded, and it is deleted when you sign out or uninstall.
• When you give a command, your phone's speech service (provided by Google) may process what you say. Their terms and privacy policy apply to that processing.
• Word translations are sent to a translation service to get the result.
• Contacts are read on your phone to find a name. We do not upload your contact list.
• We store your email address and an encrypted form of your password on our server so you can sign in. We do not sell your data and we do not show ads.
• Your sign-in is kept in your phone's encrypted storage until you sign out or uninstall.

7. Safe use
• Do not use Rex while driving or in any situation where it could distract you or put anyone at risk.
• Do not use Rex for emergencies, medical, legal or financial decisions.
• Rex asks you to confirm calls. Please read the confirmation before you tap.
• Voice lock lowers the chance that other people, or a recording of your voice, start Rex, but it cannot remove it. Do not rely on it as your only protection.
• Do not try to break, copy, reverse-engineer or misuse the app or its server, or use it to harm, harass or deceive anyone.

8. Third-party services
Rex relies on services we do not control, such as Google speech and translation, Picovoice wake-word technology, and your phone maker's apps. We are not responsible for their changes, outages or errors.

9. Limits of our responsibility
To the fullest extent the law allows, we are not responsible for losses, missed calls, wrong actions, lost data or damage that result from using Rex or from it not working. Nothing here limits any right you have under law that cannot be limited.

10. Security
We use several layers of protection, but no app or server can be made completely unhackable. Use a strong password, keep your phone locked and updated, and install Rex only from the official source we give you.

11. Changes and ending
We may update the app or these terms. Using Rex after an update means you accept the new terms. We may suspend access if the terms are broken. You can stop using Rex and uninstall it at any time.

12. Governing law
These terms are governed by the laws of India.

13. Contact
Questions or complaints: kotlin.co.rex@gmail.com"""
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/MainActivity.kt" << '__REX_EOF__'
package com.rex.assistant

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import android.provider.AlarmClock
import android.provider.ContactsContract
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.view.Gravity
import android.view.View
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.CheckBox
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Spinner
import android.widget.TextView
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private object C {
        val CARD = Color.parseColor("#17372F")
        val GOLD = Color.parseColor("#C9A55C")
        val TEAL = Color.parseColor("#4B8573")
        val INK = Color.parseColor("#0E2621")
        val MUTED = Color.parseColor("#9DB3AC")
    }

    private lateinit var prefs: Prefs
    private lateinit var titleView: TextView
    private lateinit var chatBox: LinearLayout
    private lateinit var scroll: ScrollView
    private lateinit var micBtn: TextView
    private lateinit var statusView: TextView
    private val chips = mutableMapOf<String, TextView>()

    private var recognizer: SpeechRecognizer? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var listening = false
    private var pendingAction: (() -> Unit)? = null
    private val REQ = 77
    private val ui = Handler(Looper.getMainLooper())
    private lateinit var root: LinearLayout
    private var fromWake = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        prefs = Prefs(this)
        if (Debug.isDebuggerConnected() || !prefs.termsAccepted || !Secure.isSignedIn(this)) {
            startActivity(Intent(this, GateActivity::class.java))
            finish()
            return
        }
        buildUi()
        tts = TextToSpeech(this) { st -> ttsReady = (st == TextToSpeech.SUCCESS) }
        addBubble(
            "Hi, I'm ${prefs.agentName}. Tap the mic and try:\n" +
                "• open WhatsApp\n• call Mom\n• set alarm for 7:30 am\n• timer for 5 minutes\n" +
                "• flashlight on\n• meaning of beautiful in Telugu",
            false
        )
        if (Secure.isRooted()) {
            AlertDialog.Builder(this)
                .setTitle("Security warning")
                .setMessage("This phone looks rooted or modified. Rex's protections are weaker on such phones. Use Rex only if you trust this device.")
                .setPositiveButton("I understand", null)
                .show()
        }
        if (prefs.wakeOn) {
            try {
                ContextCompat.startForegroundService(this, Intent(this, WakeService::class.java))
            } catch (e: Exception) {
            }
        }
        addOnNewIntentListener { i ->
            setIntent(i)
            handleWakeIntent(i)
        }
        handleWakeIntent(intent)
    }

    private fun handleWakeIntent(i: Intent?) {
        if (i != null && i.getBooleanExtra("listen", false)) {
            i.removeExtra("listen")
            fromWake = true
            ui.postDelayed({ if (!listening) startListening() }, 600)
        }
    }

    override fun onDestroy() {
        recognizer?.destroy()
        tts?.shutdown()
        if (::prefs.isInitialized && prefs.wakeOn) WakeService.resume(this)
        super.onDestroy()
    }

    // ---------------------------------------------------------------- app lock

    override fun onStart() {
        super.onStart()
        val now = System.currentTimeMillis()
        val recent = Secure.lastUnlock > 0 && now - Secure.lastActive < 60000
        if (!fromWake && !recent) {
            root.visibility = View.INVISIBLE
            unlock { root.visibility = View.VISIBLE }
        }
        fromWake = false
    }

    override fun onStop() {
        Secure.lastActive = System.currentTimeMillis()
        super.onStop()
    }

    private fun unlock(onOk: () -> Unit) {
        val auth = BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL
        if (BiometricManager.from(this).canAuthenticate(auth) != BiometricManager.BIOMETRIC_SUCCESS) {
            Secure.lastUnlock = System.currentTimeMillis()
            onOk()   // the phone has no screen lock set, so there is nothing to ask
            return
        }
        val prompt = BiometricPrompt(this, ContextCompat.getMainExecutor(this), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                Secure.lastUnlock = System.currentTimeMillis()
                onOk()
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                finish()
            }
        })
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle("Unlock Rex")
            .setSubtitle("Use your fingerprint, face or phone PIN")
            .setAllowedAuthenticators(auth)
            .build()
        prompt.authenticate(info)
    }

    // ---------------------------------------------------------------- UI

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun round(color: Int, radius: Float): GradientDrawable {
        val g = GradientDrawable()
        g.setColor(color)
        g.cornerRadius = radius
        return g
    }

    private fun pill(label: String, onClick: () -> Unit): TextView {
        val tv = TextView(this)
        tv.text = label
        tv.textSize = 12f
        tv.setTextColor(Color.WHITE)
        tv.setPadding(dp(10), dp(6), dp(10), dp(6))
        tv.background = round(C.CARD, dp(16).toFloat())
        tv.setOnClickListener { onClick() }
        return tv
    }

    private fun buildUi() {
        root = LinearLayout(this)
        root.orientation = LinearLayout.VERTICAL
        root.fitsSystemWindows = true
        root.setPadding(dp(18), dp(12), dp(18), dp(14))

        // top bar
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.gravity = Gravity.CENTER_VERTICAL
        val logoLp = LinearLayout.LayoutParams(dp(36), dp(36))
        logoLp.marginEnd = dp(8)
        top.addView(Ui.logo(this, 36), logoLp)
        titleView = TextView(this)
        titleView.text = prefs.agentName
        titleView.textSize = 30f
        titleView.setTextColor(Color.WHITE)
        titleView.setTypeface(titleView.typeface, android.graphics.Typeface.BOLD)
        top.addView(titleView, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        val gap1 = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        gap1.marginStart = dp(8)
        val gap2 = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        gap2.marginStart = dp(8)
        val gap0 = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        gap0.marginStart = dp(6)
        top.addView(pill("Help") { Support.show(this) }, gap0)
        top.addView(pill("Shortcuts") { showShortcuts() }, gap1)
        top.addView(pill("Settings") { showSettings() }, gap2)
        root.addView(top)

        // language chips
        val hs = HorizontalScrollView(this)
        hs.isHorizontalScrollBarEnabled = false
        val row = LinearLayout(this)
        row.orientation = LinearLayout.HORIZONTAL
        for (l in Langs.all) {
            val chip = TextView(this)
            chip.text = l.label
            chip.textSize = 15f
            chip.setPadding(dp(16), dp(8), dp(16), dp(8))
            chip.setOnClickListener {
                prefs.langCode = l.code
                refreshChips()
            }
            chips[l.code] = chip
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            lp.marginEnd = dp(8)
            row.addView(chip, lp)
        }
        hs.addView(row)
        val hsLp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        hsLp.topMargin = dp(14)
        root.addView(hs, hsLp)
        refreshChips()

        // conversation
        scroll = ScrollView(this)
        chatBox = LinearLayout(this)
        chatBox.orientation = LinearLayout.VERTICAL
        scroll.addView(chatBox)
        root.addView(scroll, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))

        // status + mic
        statusView = TextView(this)
        statusView.text = "Tap the mic and speak"
        statusView.textSize = 14f
        statusView.setTextColor(C.MUTED)
        statusView.gravity = Gravity.CENTER
        root.addView(statusView, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        micBtn = TextView(this)
        micBtn.text = "🎤"
        micBtn.textSize = 34f
        micBtn.gravity = Gravity.CENTER
        micBtn.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(C.TEAL)
        }
        micBtn.setOnClickListener { onMic() }
        val micLp = LinearLayout.LayoutParams(dp(92), dp(92))
        micLp.gravity = Gravity.CENTER_HORIZONTAL
        micLp.topMargin = dp(8)
        root.addView(micBtn, micLp)

        val dev = Ui.devCredit(this)
        val devLp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        devLp.gravity = Gravity.START
        devLp.topMargin = dp(10)
        root.addView(dev, devLp)

        setContentView(root)
    }

    private fun refreshChips() {
        for ((code, chip) in chips) {
            val sel = code == prefs.langCode
            chip.background = round(if (sel) C.GOLD else C.CARD, dp(20).toFloat())
            chip.setTextColor(if (sel) C.INK else Color.WHITE)
        }
    }

    private fun addBubble(text: String, user: Boolean) {
        val tv = TextView(this)
        tv.text = text
        tv.textSize = 16f
        tv.setTextColor(if (user) C.INK else Color.WHITE)
        tv.setPadding(dp(14), dp(10), dp(14), dp(10))
        tv.background = round(if (user) C.GOLD else C.CARD, dp(16).toFloat())
        tv.setTextIsSelectable(true)
        val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        lp.gravity = if (user) Gravity.END else Gravity.START
        lp.topMargin = dp(8)
        if (user) lp.marginStart = dp(48) else lp.marginEnd = dp(48)
        chatBox.addView(tv, lp)
        scroll.post { scroll.fullScroll(View.FOCUS_DOWN) }
    }

    private fun status(s: String) {
        statusView.text = s
    }

    private fun setMicActive(active: Boolean) {
        (micBtn.background as GradientDrawable).setColor(if (active) C.GOLD else C.TEAL)
    }

    private fun say(text: String, speakIt: Boolean = true) {
        addBubble(text, false)
        if (speakIt) speak(text, Locale.ENGLISH)
    }

    private fun speak(text: String, locale: Locale) {
        if (!prefs.speak || !ttsReady) return
        val t = tts ?: return
        val r = t.setLanguage(locale)
        if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) return
        t.speak(text, TextToSpeech.QUEUE_FLUSH, null, "rex")
    }

    // ---------------------------------------------------------------- permissions

    private fun ensure(perm: String, then: () -> Unit) {
        if (ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED) {
            then()
        } else {
            pendingAction = then
            ActivityCompat.requestPermissions(this, arrayOf(perm), REQ)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ) return
        val action = pendingAction
        pendingAction = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            action?.invoke()
        } else {
            say("I need that permission to do this. You can allow it in the phone's Settings > Apps > Rex > Permissions.")
        }
    }

    // ---------------------------------------------------------------- listening

    private fun onMic() {
        if (listening) {
            recognizer?.stopListening()
            return
        }
        tts?.stop()
        ensure(Manifest.permission.RECORD_AUDIO) { startListening() }
    }

    private fun startListening() {
        if (prefs.wakeOn) {
            WakeService.pause(this)
            ui.postDelayed({ doStartListening() }, 350)
        } else {
            doStartListening()
        }
    }

    private fun resumeWake() {
        if (prefs.wakeOn) WakeService.resume(this)
    }

    private fun doStartListening() {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            resumeWake()
            say("Speech recognition isn't available on this phone. Please install or enable the Google app.")
            return
        }
        recognizer?.destroy()
        val r = SpeechRecognizer.createSpeechRecognizer(this)
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) { status("Listening… speak now") }
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() { status("Thinking…") }
            override fun onError(error: Int) {
                listening = false
                resumeWake()
                setMicActive(false)
                status("Tap the mic and speak")
                showError(error)
            }
            override fun onResults(results: Bundle?) {
                listening = false
                resumeWake()
                setMicActive(false)
                status("Tap the mic and speak")
                val list = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: arrayListOf()
                handleSpoken(list)
            }
            override fun onPartialResults(partialResults: Bundle?) {
                val l = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                if (l != null && l.isNotEmpty()) status(l[0])
            }
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        val lang = Langs.byCode(prefs.langCode)
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang.tag)
        i.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
        listening = true
        setMicActive(true)
        r.startListening(i)
    }

    private fun showError(error: Int) {
        val lang = Langs.byCode(prefs.langCode).label
        when (error) {
            SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                say("I didn't catch that. Tap the mic and try again.", false)
            SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT, SpeechRecognizer.ERROR_SERVER ->
                say("Speech recognition needs the internet for $lang. Please check your connection.", false)
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                say("Please allow the microphone for Rex in the phone's settings.", false)
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY ->
                say("The speech service is busy. Try again in a moment.", false)
            12, 13 ->
                say("This phone's speech service doesn't support $lang yet. Open Settings > Google > Voice (or the Google app) and add $lang.", false)
            else -> say("Something went wrong with listening (code $error). Please try again.", false)
        }
    }

    private fun handleSpoken(candidates: List<String>) {
        if (candidates.isEmpty()) {
            say("I didn't catch that. Tap the mic and try again.", false)
            return
        }
        addBubble(candidates[0], true)
        val shortcuts = prefs.shortcuts()
        var chosen: Cmd = Cmd.Unknown
        for (c in candidates) {
            val cmd = Parser.parse(c, prefs.agentName, shortcuts)
            if (cmd !is Cmd.Unknown && !(cmd is Cmd.Open && !cmd.explicit)) {
                chosen = cmd
                break
            }
        }
        if (chosen is Cmd.Unknown) {
            // maybe it is just an app name, like "WhatsApp"
            chosen = Parser.parse(candidates[0], prefs.agentName, shortcuts)
        }
        execute(chosen)
    }

    // ---------------------------------------------------------------- doing things

    private fun execute(cmd: Cmd) {
        when (cmd) {
            is Cmd.Open -> openApp(cmd.text, cmd.explicit)
            is Cmd.Call -> callPerson(cmd.who)
            is Cmd.Alarm -> setAlarm(cmd.hour, cmd.minute)
            is Cmd.Timer -> setTimer(cmd.seconds)
            is Cmd.Torch -> torch(cmd.on)
            is Cmd.Volume -> volume(cmd.dir)
            is Cmd.Meaning -> meaning(cmd.word, cmd.target)
            is Cmd.RunShortcut -> runShortcut(cmd.s)
            is Cmd.Unknown -> notUnderstood()
        }
    }

    private fun notUnderstood() {
        say("Sorry, I didn't understand that. Try “open WhatsApp” or “call Mom”.")
    }

    private fun openApp(text: String, explicit: Boolean) {
        val app = Apps.find(this, text)
        if (app == null) {
            if (explicit) say("I couldn't find that app. You can add a shortcut for it.") else notUnderstood()
            return
        }
        val i = packageManager.getLaunchIntentForPackage(app.pkg)
        if (i == null) {
            say("I can't open ${app.label}.")
            return
        }
        say("Opening ${app.label}")
        startActivity(i)
    }

    private fun callPerson(who: String) {
        if (who.isEmpty()) {
            say("Who should I call? Say, for example, “call Mom”.")
            return
        }
        val digits = who.filter { it.isDigit() || it == '+' }
        if (digits.count { it.isDigit() } >= 7) {
            confirmCall(digits, digits)
            return
        }
        ensure(Manifest.permission.READ_CONTACTS) {
            val hit = findContact(who)
            if (hit == null) {
                say("I couldn't find “$who” in your contacts. Tip: add a shortcut so I know who that is.")
            } else {
                confirmCall(hit.first, hit.second)
            }
        }
    }

    private fun findContact(who: String): Pair<String, String>? {
        val variants = LinkedHashSet<String>()
        variants.add(who)
        for (tok in who.split(" ")) {
            variants.add(tok)
            variants.add(Phrases.stripSuffix(tok))
        }
        for (v in variants) {
            if (v.length < 2) continue
            val c = contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER),
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " LIKE ?",
                arrayOf("%$v%"),
                null
            )
            if (c != null) {
                c.use {
                    if (it.moveToFirst()) return Pair(it.getString(0), it.getString(1))
                }
            }
        }
        return null
    }

    private fun confirmCall(name: String, number: String) {
        speak("Call $name?", Locale.ENGLISH)
        AlertDialog.Builder(this)
            .setTitle("Call $name?")
            .setMessage(number)
            .setPositiveButton("Call") { _, _ ->
                ensure(Manifest.permission.CALL_PHONE) {
                    try {
                        startActivity(Intent(Intent.ACTION_CALL, Uri.parse("tel:" + Uri.encode(number))))
                    } catch (e: Exception) {
                        say("I couldn't place the call.")
                    }
                }
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun setAlarm(h: Int, m: Int) {
        if (h < 0) {
            say("What time? Say, for example, “set alarm for 7:30 am”.")
            return
        }
        try {
            val i = Intent(AlarmClock.ACTION_SET_ALARM)
            i.putExtra(AlarmClock.EXTRA_HOUR, h)
            i.putExtra(AlarmClock.EXTRA_MINUTES, m)
            i.putExtra(AlarmClock.EXTRA_SKIP_UI, true)
            startActivity(i)
            val h12 = if (h % 12 == 0) 12 else h % 12
            say("Alarm set for $h12:" + "%02d".format(m) + if (h < 12) " AM" else " PM")
        } catch (e: Exception) {
            say("I couldn't set the alarm on this phone.")
        }
    }

    private fun setTimer(seconds: Int) {
        if (seconds <= 0) {
            say("For how long? Say, for example, “timer for 5 minutes”.")
            return
        }
        try {
            val i = Intent(AlarmClock.ACTION_SET_TIMER)
            i.putExtra(AlarmClock.EXTRA_LENGTH, seconds)
            i.putExtra(AlarmClock.EXTRA_SKIP_UI, true)
            startActivity(i)
            val mins = seconds / 60
            val secs = seconds % 60
            say("Timer started for " + (if (mins > 0) "$mins min " else "") + (if (secs > 0) "$secs sec" else ""))
        } catch (e: Exception) {
            say("I couldn't start the timer on this phone.")
        }
    }

    private fun torch(on: Boolean) {
        try {
            val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            var id: String? = null
            for (cid in cm.cameraIdList) {
                if (cm.getCameraCharacteristics(cid).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true) {
                    id = cid
                    break
                }
            }
            if (id == null) {
                say("This phone has no flashlight.")
                return
            }
            cm.setTorchMode(id, on)
            say(if (on) "Flashlight on" else "Flashlight off")
        } catch (e: Exception) {
            say("I couldn't use the flashlight.")
        }
    }

    private fun volume(dir: Int) {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        when (dir) {
            1 -> {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI)
                say("Volume up", false)
            }
            -1 -> {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI)
                say("Volume down", false)
            }
            0 -> {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI)
                say("Muted", false)
            }
            else -> say("Volume up or down? Say, for example, “volume up”.")
        }
    }

    private fun meaning(word: String, targetCode: String?) {
        if (word.isEmpty()) {
            say("Which word? Say, for example, “meaning of beautiful in Telugu”.")
            return
        }
        val srcCode = Langs.scriptOf(word)
        val tgtCode: String? = targetCode ?: if (srcCode == "en") {
            if (prefs.langCode != "en") prefs.langCode else null
        } else {
            "en"
        }
        if (tgtCode == null) {
            say("Which language? Say, for example, “meaning of $word in Telugu”.")
            return
        }
        if (tgtCode == srcCode) {
            say("That word is already in ${Langs.byCode(tgtCode).label}.")
            return
        }
        val src = Langs.byCode(srcCode)
        val tgt = Langs.byCode(tgtCode)
        status("Translating…")
        Translator.translate(word, src, tgt, { msg -> status(msg) }, { result, _ ->
            status("Tap the mic and speak")
            if (result == null) {
                say("I couldn't translate that. Please check your internet connection and try again.")
            } else {
                addBubble("$word → $result  (${tgt.label})", false)
                speak(result, tgt.locale)
            }
        })
    }

    private fun runShortcut(s: Shortcut) {
        when (s.type) {
            "app" -> openApp(Parser.norm(s.target), true)
            "call" -> confirmCall(s.phrase, s.target)
            "url" -> {
                var u = s.target.trim()
                if (!u.startsWith("http")) u = "https://$u"
                say("Opening ${s.phrase}")
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)))
                } catch (e: Exception) {
                    say("I couldn't open that link.")
                }
            }
        }
    }

    // ---------------------------------------------------------------- dialogs

    private fun field(hint: String, text: String = ""): EditText {
        val e = EditText(this)
        e.hint = hint
        e.setText(text)
        e.setSingleLine(true)
        return e
    }

    private fun showSettings() {
        val box = LinearLayout(this)
        box.orientation = LinearLayout.VERTICAL
        box.setPadding(dp(20), dp(8), dp(20), 0)
        val name = field("Agent name", prefs.agentName)
        val wakeBox = CheckBox(this)
        wakeBox.text = "Always listen for “Hey ${prefs.agentName}” (runs in the background)"
        wakeBox.isChecked = prefs.wakeOn
        val speakBox = CheckBox(this)
        speakBox.text = "Speak replies out loud"
        speakBox.isChecked = prefs.speak
        val voiceBox = CheckBox(this)
        voiceBox.text = "Only obey my voice (voice lock)"
        voiceBox.isChecked = prefs.voiceLock && Secure.profileBytes(this) != null
        val voiceRec = TextView(this)
        voiceRec.text = if (Secure.profileBytes(this) != null) "Re-record my voice" else "Record my voice (about 30 seconds)"
        voiceRec.setTextColor(C.GOLD)
        voiceRec.setPadding(0, dp(8), 0, dp(8))
        voiceRec.setOnClickListener { showVoiceSetup() }
        val hint = TextView(this)
        hint.text = "The wake phrase follows the agent name, so use English letters for it. Speech recognition uses Google's voice service, so Telugu, Hindi, Malayalam and Tamil may need internet. Hands-free listening works best while the phone is unlocked."
        hint.textSize = 12f
        hint.setPadding(0, dp(8), 0, dp(8))
        val terms = TextView(this)
        terms.text = "Terms & Conditions"
        terms.setTextColor(C.GOLD)
        terms.setPadding(0, dp(10), 0, dp(10))
        terms.setOnClickListener { showTermsDialog() }
        val out = TextView(this)
        out.text = "Sign out"
        out.setTextColor(Color.parseColor("#F2B8B5"))
        out.setPadding(0, dp(10), 0, dp(10))
        out.setOnClickListener {
            AlertDialog.Builder(this)
                .setTitle("Sign out?")
                .setMessage("You will need your Gmail, password and a new code to sign in again.")
                .setPositiveButton("Sign out") { _, _ -> signOut() }
                .setNegativeButton("Cancel", null)
                .show()
        }
        box.addView(name)
        box.addView(wakeBox)
        box.addView(speakBox)
        box.addView(voiceBox)
        box.addView(voiceRec)
        box.addView(hint)
        box.addView(terms)
        box.addView(out)
        val sv = ScrollView(this)
        sv.addView(box)
        AlertDialog.Builder(this)
            .setTitle("Settings")
            .setView(sv)
            .setPositiveButton("Save") { _, _ ->
                val newName = name.text.toString().trim().ifEmpty { "Rex" }
                val changed = newName != prefs.agentName
                prefs.agentName = newName
                prefs.speak = speakBox.isChecked
                titleView.text = prefs.agentName
                var voiceChanged = false
                if (voiceBox.isChecked && Secure.profileBytes(this) == null) {
                    say("Record your voice first, then switch voice lock on.", false)
                } else if (voiceBox.isChecked != prefs.voiceLock) {
                    prefs.voiceLock = voiceBox.isChecked
                    voiceChanged = true
                }
                if (wakeBox.isChecked && !prefs.wakeOn) {
                    enableWake()
                } else if (!wakeBox.isChecked && prefs.wakeOn) {
                    disableWake()
                } else if (wakeBox.isChecked && (changed || voiceChanged)) {
                    WakeService.reload(this)
                }
                say("Okay, my name is ${prefs.agentName}.")
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun showTermsDialog() {
        val tv = TextView(this)
        tv.text = Legal.TERMS
        tv.setPadding(dp(20), dp(12), dp(20), dp(12))
        val sv = ScrollView(this)
        sv.addView(tv)
        AlertDialog.Builder(this).setTitle("Terms & Conditions").setView(sv).setPositiveButton("Close", null).show()
    }

    private fun showVoiceSetup() {
        ensure(Manifest.permission.RECORD_AUDIO) {
            val box = LinearLayout(this)
            box.orientation = LinearLayout.VERTICAL
            box.setPadding(dp(20), dp(8), dp(20), 0)
            val info = TextView(this)
            info.text = "Find a quiet place. Tap Start, then speak naturally for about 30 seconds: read a page aloud or tell a story, in any language. Only your voice should be heard. Your voice profile stays on this phone, encrypted."
            val progress = TextView(this)
            progress.textSize = 18f
            progress.setPadding(0, dp(14), 0, 0)
            box.addView(info)
            box.addView(progress)
            var started = false
            val dialog = AlertDialog.Builder(this)
                .setTitle("Record my voice")
                .setView(box)
                .setPositiveButton("Start", null)
                .setNegativeButton("Cancel") { _, _ ->
                    VoiceLock.cancel()
                    if (started) resumeWake()
                }
                .create()
            dialog.setOnShowListener {
                dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                    if (started) return@setOnClickListener
                    started = true
                    dialog.getButton(AlertDialog.BUTTON_POSITIVE).isEnabled = false
                    if (prefs.wakeOn) WakeService.pause(this)
                    progress.text = "Listening… 0%"
                    ui.postDelayed({
                        VoiceLock.enroll(this, { pct -> progress.text = "Listening… $pct%" }, { ok, msg ->
                            if (ok) {
                                prefs.voiceLock = true
                                if (prefs.wakeOn) WakeService.reload(this)
                                dialog.dismiss()
                                say("Voice lock is ready. When “Hey ${prefs.agentName}” listening is on, Rex now ignores other voices.", false)
                            } else {
                                resumeWake()
                                progress.text = msg
                                started = false
                                dialog.getButton(AlertDialog.BUTTON_POSITIVE).isEnabled = true
                            }
                        })
                    }, 500)
                }
            }
            dialog.show()
        }
    }

    private fun signOut() {
        WakeService.stop(this)
        prefs.wakeOn = false
        Secure.clear(this)
        startActivity(Intent(this, GateActivity::class.java))
        finish()
    }

    private fun enableWake() {
        ensure(Manifest.permission.RECORD_AUDIO) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 78)
            }
            if (!Settings.canDrawOverlays(this)) {
                AlertDialog.Builder(this)
                    .setTitle("One more permission")
                    .setMessage("So Rex can open itself when you say “Hey ${prefs.agentName}”, please allow “Display over other apps” for Rex on the next screen.")
                    .setPositiveButton("Open settings") { _, _ ->
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    }
                    .setNegativeButton("Later", null)
                    .show()
            }
            prefs.wakeOn = true
            ContextCompat.startForegroundService(this, Intent(this, WakeService::class.java))
            say("Always-listening is on. Look for the Rex notification.", false)
        }
    }

    private fun disableWake() {
        prefs.wakeOn = false
        WakeService.stop(this)
        say("Always-listening is off.", false)
    }

    private fun showShortcuts() {
        val list = prefs.shortcuts()
        val box = LinearLayout(this)
        box.orientation = LinearLayout.VERTICAL
        box.setPadding(dp(20), dp(8), dp(20), 0)
        val holder = arrayOfNulls<AlertDialog>(1)
        if (list.isEmpty()) {
            val tv = TextView(this)
            tv.text = "No shortcuts yet. Add one, like “my mom” → call a number, or “news” → open a website."
            box.addView(tv)
        }
        for (s in list) {
            val row = TextView(this)
            val what = when (s.type) {
                "app" -> "open app"
                "call" -> "call"
                else -> "open site"
            }
            row.text = "“${s.phrase}” → $what ${s.target}   (tap to delete)"
            row.setPadding(0, dp(10), 0, dp(10))
            row.setOnClickListener {
                val rest = prefs.shortcuts()
                rest.removeAll { it.phrase == s.phrase && it.target == s.target }
                prefs.saveShortcuts(rest)
                holder[0]?.dismiss()
                showShortcuts()
            }
            box.addView(row)
        }
        val sv = ScrollView(this)
        sv.addView(box)
        val d = AlertDialog.Builder(this)
            .setTitle("Shortcuts")
            .setView(sv)
            .setPositiveButton("Add") { _, _ -> showAddShortcut() }
            .setNegativeButton("Close", null)
            .create()
        holder[0] = d
        d.show()
    }

    private fun showAddShortcut() {
        val box = LinearLayout(this)
        box.orientation = LinearLayout.VERTICAL
        box.setPadding(dp(20), dp(8), dp(20), 0)
        val phrase = field("What you will say (e.g. my mom)")
        val type = Spinner(this)
        val types = listOf("Open an app", "Call a number", "Open a website")
        type.adapter = ArrayAdapter(this, android.R.layout.simple_spinner_dropdown_item, types)
        val target = field("App name")
        type.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                target.hint = when (position) {
                    0 -> "App name (e.g. WhatsApp)"
                    1 -> "Phone number"
                    else -> "Website (e.g. news.google.com)"
                }
            }
            override fun onNothingSelected(parent: AdapterView<*>?) {}
        }
        box.addView(phrase)
        box.addView(type)
        box.addView(target)
        AlertDialog.Builder(this)
            .setTitle("New shortcut")
            .setView(box)
            .setPositiveButton("Save") { _, _ ->
                val p = phrase.text.toString().trim()
                val t = target.text.toString().trim()
                if (p.isEmpty() || t.isEmpty()) {
                    say("A shortcut needs both a phrase and a target.", false)
                } else {
                    val kind = when (type.selectedItemPosition) {
                        0 -> "app"
                        1 -> "call"
                        else -> "url"
                    }
                    val all = prefs.shortcuts()
                    all.add(Shortcut(p, kind, t))
                    prefs.saveShortcuts(all)
                    say("Shortcut saved: “$p”", false)
                }
            }
            .setNegativeButton("Cancel", null)
            .show()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Net.kt" << '__REX_EOF__'
package com.rex.assistant

import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

// Talks to the Rex server (HTTPS only). The server may be asleep for up to a minute on a free plan.
object Net {
    private val main = Handler(Looper.getMainLooper())

    fun post(path: String, body: JSONObject, done: (Int, JSONObject?) -> Unit) {
        Thread {
            var code = -1
            var json: JSONObject? = null
            try {
                val c = URL(BuildConfig.API_URL.trimEnd('/') + path).openConnection() as HttpURLConnection
                c.requestMethod = "POST"
                c.connectTimeout = 30000
                c.readTimeout = 90000
                c.setRequestProperty("Content-Type", "application/json")
                c.doOutput = true
                c.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
                code = c.responseCode
                val stream = if (code in 200..299) c.inputStream else c.errorStream
                val text = stream?.bufferedReader()?.readText() ?: ""
                json = try { JSONObject(text) } catch (e: Exception) { null }
            } catch (e: Exception) {
                code = -1
            }
            main.post { done(code, json) }
        }.start()
    }

    // Turns a server reply into a message a person can read
    fun message(code: Int, json: JSONObject?): String {
        if (code == -1) return "Can't reach the server. Check your internet and try again in a minute."
        val d = json?.opt("detail")
        if (d is String) return d
        return "Something went wrong (code $code). Please try again."
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Phrases.kt" << '__REX_EOF__'
package com.rex.assistant

// Words that trigger each command, in English, Telugu, Hindi, Malayalam and Tamil.
object Phrases {
    val OPEN = listOf(
        "open", "launch", "తెరువ", "తెరవ", "ఓపెన్", "खोल", "ओपन", "തുറ", "ഓപ്പൺ", "ഓപ്പണ്", "திற", "ஓபன்"
    )
    val CALL_STRONG = listOf(
        "call", "dial", "కాల్", "డయల్", "कॉल", "डायल", "കോൾ", "ഡയൽ", "വിളി", "கால்", "டயல்", "அழை"
    )
    val CALL_WEAK = listOf("phone", "ఫోన్", "फोन", "फ़ोन", "ഫോൺ", "போன்")
    val ALARM = listOf("alarm", "wake me", "అలారం", "अलार्म", "അലാറം", "அலாரம்")
    val TIMER = listOf("timer", "టైమర్", "टाइमर", "ടൈമർ", "டைமர்")
    val TORCH = listOf(
        "flashlight", "flash light", "torch", "టార్చ్", "ఫ్లాష్", "टॉर्च", "फ्लैश", "ടോർച്ച്", "ഫ്ലാഷ്", "டார்ச்", "ஃப்ளாஷ்"
    )
    val OFF = listOf("off", "బంద్", "ఆఫ్", "ఆపు", "ఆర్పు", "बंद", "ഓഫ്", "ഓഫ", "ஆஃப்", "அணை", "நிறுத்து")
    val VOLUME = listOf("volume", "వాల్యూమ్", "वॉल्यूम", "वोल्यूम", "വോളിയം", "வால்யூம்")
    val UP = listOf("up", "increase", "louder", "పెంచ", "बढ़ा", "बढा", "കൂട്ട", "கூட்ட", "அதிக")
    val DOWN = listOf("down", "decrease", "lower", "తగ్గ", "कम", "घटा", "കുറ", "குறை")
    val MUTE = listOf("mute", "silent", "మ్యూట్", "म्यूट", "മ്യൂട്ട്", "ம்யூட்")
    val MEANING = listOf(
        "meaning", "translate", "అర్థం", "అనువద", "మీనింగ్", "मतलब", "अर्थ", "अनुवाद", "मीनिंग",
        "അർത്ഥം", "വിവർത്തന", "മീനിംഗ്", "அர்த்தம்", "மீனிங்", "மொழிபெயர்"
    )

    val PM = listOf("evening", "night", "afternoon", "సాయంత్రం", "రాత్రి", "మధ్యాహ్నం", "शाम", "रात", "दोपहर",
        "വൈകുന്നേരം", "രാത്രി", "ഉച്ച", "மாலை", "இரவு", "மதியம்")
    val AM = listOf("morning", "ఉదయం", "తెల్లవారు", "सुबह", "सवेरे", "രാവിലെ", "காலை")

    val HOUR = listOf("hour", "hr", "గంట", "घंटा", "घंटे", "മണിക്കൂർ", "மணி")
    val MIN = listOf("minute", "min", "నిమిష", "मिनट", "മിനിറ്റ്", "நிமிட")
    val SEC = listOf("second", "sec", "సెక", "सेकंड", "सेकेंड", "സെക്കൻഡ്", "வினாடி")

    // Small words that carry no meaning for a command
    val FILLERS = setOf(
        "the", "a", "an", "to", "of", "in", "into", "for", "me", "my", "please", "app", "application", "and", "on",
        "at", "set", "what", "is", "does", "do", "you", "say", "tell", "how", "word", "hey", "ok", "okay", "up", "down",
        "చెయ్యి", "చేయి", "చేయండి", "చెయ్యండి", "చేసి", "కి", "కు", "ను", "లో", "అంటే", "ఏమిటి", "ఏంటి", "చెప్పు", "చెప్పండి",
        "పదం", "ఒక", "దయచేసి", "యాప్",
        "करो", "कीजिए", "करें", "कर", "दो", "का", "की", "के", "में", "को", "से", "बताओ", "बताइए", "बताएं", "क्या", "है",
        "शब्द", "कृपया", "ऐप", "एप", "एप्प",
        "ചെയ്യൂ", "ചെയ്യുക", "ലെ", "ന്റെ", "എന്താണ്", "പറയൂ", "വാക്ക്", "ദയവായി", "ആപ്പ്",
        "செய்", "பண்ணு", "பண்ணுங்க", "செய்யுங்கள்", "இல்", "என்ன", "சொல்", "சொல்லு", "வார்த்தை", "தயவுசெய்து", "ஆப்"
    )

    private val SUFFIXES = listOf("కి", "కు", "ను", "ని", "को", "से", "க்கு", "നെ", "ക്ക്")
    fun stripSuffix(tok: String): String {
        for (s in SUFFIXES) {
            if (tok.endsWith(s) && tok.length - s.length >= 2) return tok.removeSuffix(s)
        }
        return tok
    }

    // App names spoken in other scripts -> the Latin app name to look for
    val ALIASES: Map<String, List<String>> = mapOf(
        "whatsapp" to listOf("వాట్సాప్", "వాట్సప్", "व्हाट्सएप", "व्हाट्सऐप", "वॉट्सऐप", "वाट्सएप", "വാട്സ്ആപ്പ്", "വാട്സാപ്പ്", "வாட்ஸ்அப்", "வாட்சப்"),
        "youtube" to listOf("యూట్యూబ్", "यूट्यूब", "യൂട്യൂബ്", "யூடியூப்"),
        "camera" to listOf("కెమెరా", "कैमरा", "ക്യാമറ", "கேமரா"),
        "settings" to listOf("సెట్టింగ్స్", "సెట్టింగ్", "सेटिंग", "സെറ്റിംഗ്", "செட்டிங்ஸ்", "அமைப்புகள்"),
        "maps" to listOf("మ్యాప్స్", "मैप्स", "മാപ്സ്", "மேப்ஸ்"),
        "chrome" to listOf("క్రోమ్", "क्रोम", "ക്രോം", "குரோம்"),
        "gallery" to listOf("గ్యాలరీ", "गैलरी", "ഗാലറി", "கேலரி"),
        "photos" to listOf("ఫోటోలు", "फोटो", "ഫോട്ടോ", "புகைப்பட"),
        "calculator" to listOf("కాలిక్యులేటర్", "कैलकुलेटर", "കാൽക്കുലേറ്റർ", "கால்குலேட்டர்"),
        "clock" to listOf("క్లాక్", "घड़ी", "ക്ലോക്ക്", "கடிகாரம்"),
        "instagram" to listOf("ఇన్‌స్టాగ్రామ్", "ఇన్స్టాగ్రామ్", "इंस्टाग्राम", "ഇൻസ്റ്റാഗ്രാം", "இன்ஸ்டாகிராம்"),
        "facebook" to listOf("ఫేస్‌బుక్", "ఫేస్బుక్", "फेसबुक", "ഫേസ്ബുക്ക്", "பேஸ்புக்"),
        "gmail" to listOf("జీమెయిల్", "जीमेल", "ജിമെയിൽ", "ஜிமெயில்"),
        "play store" to listOf("ప్లే స్టోర్", "प्ले स्टोर", "പ്ലേ സ്റ്റോർ", "பிளே ஸ்டோர்"),
        "telegram" to listOf("టెలిగ్రామ్", "टेलीग्राम", "ടെലിഗ്രാം", "டெலிகிராம்"),
        "messages" to listOf("మెసేజెస్", "మెసేజ్", "मैसेज", "സന്ദേശ", "மெசேஜ்"),
        "phonepe" to listOf("ఫోన్ పే", "ఫోన్‌పే", "फोनपे", "ഫോൺപേ", "போன்பே"),
        "pay" to listOf("గూగుల్ పే", "गूगल पे", "ഗൂഗിൾ പേ", "கூகிள் பே"),
        "spotify" to listOf("స్పాటిఫై", "स्पॉटिफाई", "സ്പോട്ടിഫൈ", "ஸ்பாட்டிஃபை"),
        "contacts" to listOf("కాంటాక్ట్స్", "కాంటాక్ట్", "कॉन्टैक्ट", "കോണ്ടാക്ട്", "காண்டாக்ட்")
    )
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Prefs.kt" << '__REX_EOF__'
package com.rex.assistant

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

data class Shortcut(val phrase: String, val type: String, val target: String)

class Prefs(ctx: Context) {
    private val sp = ctx.getSharedPreferences("rex", Context.MODE_PRIVATE)

    var agentName: String
        get() = sp.getString("agent", "Rex") ?: "Rex"
        set(v) { sp.edit().putString("agent", v.trim().ifEmpty { "Rex" }).apply() }

    var langCode: String
        get() = sp.getString("lang", "en") ?: "en"
        set(v) { sp.edit().putString("lang", v).apply() }

    var speak: Boolean
        get() = sp.getBoolean("speak", true)
        set(v) { sp.edit().putBoolean("speak", v).apply() }

    var wakeOn: Boolean
        get() = sp.getBoolean("wake", false)
        set(v) { sp.edit().putBoolean("wake", v).apply() }

    var voiceLock: Boolean
        get() = sp.getBoolean("voice_lock", false)
        set(v) { sp.edit().putBoolean("voice_lock", v).apply() }

    var termsAccepted: Boolean
        get() = sp.getBoolean("terms_v1", false)
        set(v) { sp.edit().putBoolean("terms_v1", v).apply() }

    fun shortcuts(): MutableList<Shortcut> {
        val out = mutableListOf<Shortcut>()
        try {
            val arr = JSONArray(sp.getString("shortcuts", "[]"))
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                out.add(Shortcut(o.getString("p"), o.getString("t"), o.getString("g")))
            }
        } catch (e: Exception) {
        }
        return out
    }

    fun saveShortcuts(list: List<Shortcut>) {
        val arr = JSONArray()
        for (s in list) {
            arr.put(JSONObject().put("p", s.phrase).put("t", s.type).put("g", s.target))
        }
        sp.edit().putString("shortcuts", arr.toString()).apply()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Secure.kt" << '__REX_EOF__'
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
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Support.kt" << '__REX_EOF__'
package com.rex.assistant

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.ScrollView
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import java.util.Locale

// Help centre: an instant answer bot (works offline) and a button to email the support team.
object Support {
    const val EMAIL = "kotlin.co.rex@gmail.com"

    private val FAQ: List<Pair<List<String>, String>> = listOf(
        listOf("hey rex", "wake", "always", "background", "listening", "activate") to
            "Open Settings in Rex and switch on “Always listen”. Allow the microphone and notifications, and also “Display over other apps” so Rex can open itself. You will see a Rex notification while it listens. It works best when the phone is unlocked. After you restart your phone, open Rex once to turn listening back on.",
        listOf("rename", "name", "change name", "wake word") to
            "In Settings, type a new agent name and Save. If “Always listen” is on, Rex trains the new wake phrase (for example “Hey Jarvis”) the next time it is online. This can take a few seconds.",
        listOf("language", "telugu", "hindi", "tamil", "malayalam", "english") to
            "Tap a language chip under the title (English, తెలుగు, हिन्दी, മലയാളം, தமிழ்) before you speak. Speech recognition uses Google's voice service and usually needs internet. If a language is missing, open the Google app > Settings > Voice and add it.",
        listOf("shortcut", "custom", "my own") to
            "Tap Shortcuts, then Add. Choose a phrase (like “my mom”), pick Open an app, Call a number or Open a website, and enter the target. Say the phrase and Rex does it.",
        listOf("call", "contact", "phone number") to
            "Say “call” and a name. Rex looks in your contacts and asks you to confirm before it dials. If the name is spelled differently in your contacts, add a shortcut for that person.",
        listOf("alarm", "timer", "wake me") to
            "Say “set alarm for 7:30 am” or “timer for 5 minutes”. Rex uses your phone's clock app.",
        listOf("meaning", "translate", "translation", "word") to
            "Say “meaning of beautiful in Telugu”. Rex translates the word and speaks it. The first time a language pair is used it may download a small language pack.",
        listOf("otp", "code", "email", "gmail", "verification") to
            "Check your Gmail inbox and spam folder for the 6-digit code. It expires in 10 minutes. You can ask for a new code after one minute. If it never arrives, email support.",
        listOf("password", "forgot", "reset", "login", "sign in", "log in") to
            "On the sign-in screen tap “Forgot password?”, enter your Gmail, then the code we email you and a new password. Passwords need at least 8 characters with a letter and a number.",
        listOf("lock", "fingerprint", "unlock", "biometric", "pin") to
            "Rex asks for your fingerprint, face or phone PIN when you open it, and again after you have been away for a minute. Set a screen lock on your phone if you have not already.",
        listOf("privacy", "data", "safe", "secure", "hack", "protect") to
            "Rex protects you with a sign-in with a one-time code, a phone unlock check, encrypted storage, confirmation before calls, blocked screenshots, secure connections only, and a warning on rooted phones. No app can promise to be unhackable, so keep your phone locked and your password private. See Terms in Settings.",
        listOf("battery", "slow", "drain") to
            "Always-on listening uses some battery. If it stops after a while, open your phone's battery settings and set Rex to “Unrestricted” or “Don't optimise”.",
        listOf("permission", "allow", "denied") to
            "Open your phone's Settings > Apps > Rex > Permissions and allow the one you need (microphone, contacts, phone).",
        listOf("voice lock", "my voice", "other person", "only me") to
            "Open Settings, tap “Record my voice”, and speak naturally for about 30 seconds in a quiet place. Then tick “Only obey my voice” and Save. After that, “Hey Rex” only works for your voice, and the notification tells you when it ignored someone else. If it rejects you, record again in a quiet place. Voice lock lowers the risk but is not perfect, so calls still ask for your tap.",
        listOf("not working", "error", "problem", "bug", "crash") to
            "Please try closing and reopening Rex, then check your internet and permissions. If it still fails, tap “Email support” and tell us what you said and what happened."
    )

    fun answer(q: String): String? {
        val t = q.lowercase(Locale.ROOT)
        var best: String? = null
        var bestScore = 0
        for ((keys, ans) in FAQ) {
            val score = keys.count { t.contains(it) }
            if (score > bestScore) {
                best = ans
                bestScore = score
            }
        }
        return best
    }

    fun emailIntent(ctx: Context): Intent {
        val i = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:"))
        i.putExtra(Intent.EXTRA_EMAIL, arrayOf(EMAIL))
        i.putExtra(Intent.EXTRA_SUBJECT, "Rex support (version " + BuildConfig.VERSION_NAME + ")")
        i.putExtra(
            Intent.EXTRA_TEXT,
            "Phone: " + Build.MODEL + ", Android " + Build.VERSION.RELEASE + "\n\nPlease describe your problem:\n"
        )
        return i
    }

    fun show(activity: AppCompatActivity) {
        val box = LinearLayout(activity)
        box.orientation = LinearLayout.VERTICAL
        box.setPadding(Ui.dp(activity, 16), Ui.dp(activity, 8), Ui.dp(activity, 16), 0)

        val chat = LinearLayout(activity)
        chat.orientation = LinearLayout.VERTICAL
        val sv = ScrollView(activity)
        sv.addView(chat)
        box.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Ui.dp(activity, 260)))

        fun bubble(text: String, user: Boolean) {
            val tv = Ui.label(activity, text, 14f, if (user) Ui.INK else Color.WHITE)
            tv.setPadding(Ui.dp(activity, 12), Ui.dp(activity, 8), Ui.dp(activity, 12), Ui.dp(activity, 8))
            tv.background = Ui.round(if (user) Ui.GOLD else Ui.CARD, Ui.dp(activity, 14).toFloat())
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            lp.gravity = if (user) Gravity.END else Gravity.START
            lp.topMargin = Ui.dp(activity, 6)
            chat.addView(tv, lp)
            sv.post { sv.fullScroll(View.FOCUS_DOWN) }
        }

        bubble("Hi! I'm the Rex helper. Ask me anything, for example “how do I change the wake word?”", false)

        val input = Ui.input(activity, "Type your question")
        val send = Ui.button(activity, "Send") {
            val q = input.text.toString().trim()
            if (q.isNotEmpty()) {
                bubble(q, true)
                input.setText("")
                val a = answer(q)
                bubble(
                    a ?: "I don't have an answer for that yet. Tap “Email support” and our team will help you at $EMAIL.",
                    false
                )
            }
        }
        box.addView(input, Ui.params(activity, 8))
        box.addView(send, Ui.params(activity, 8))

        AlertDialog.Builder(activity)
            .setTitle("Help & support")
            .setView(box)
            .setPositiveButton("Email support") { _, _ ->
                try {
                    activity.startActivity(Intent.createChooser(emailIntent(activity), "Email support"))
                } catch (e: Exception) {
                }
            }
            .setNegativeButton("Close", null)
            .show()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Translator.kt" << '__REX_EOF__'
package com.rex.assistant

import android.os.Handler
import android.os.Looper
import com.google.mlkit.nl.translate.TranslatorOptions
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.common.model.DownloadConditions
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

// Translates a word. Uses Google ML Kit (works offline after a one-time download) where the language is supported,
// and a free web fallback for the rest (Malayalam).
object Translator {
    private val main = Handler(Looper.getMainLooper())

    fun translate(text: String, src: Lang, tgt: Lang, status: (String) -> Unit, done: (String?, String?) -> Unit) {
        if (src.kit != null && tgt.kit != null) {
            val options = TranslatorOptions.Builder()
                .setSourceLanguage(src.kit)
                .setTargetLanguage(tgt.kit)
                .build()
            val tr = Translation.getClient(options)
            status("Getting the language pack (first time only)…")
            tr.downloadModelIfNeeded(DownloadConditions.Builder().build())
                .addOnSuccessListener {
                    tr.translate(text)
                        .addOnSuccessListener { out -> tr.close(); done(out, null) }
                        .addOnFailureListener { e -> tr.close(); web(text, src, tgt, done, e.message) }
                }
                .addOnFailureListener { e ->
                    tr.close()
                    web(text, src, tgt, done, e.message)
                }
        } else {
            web(text, src, tgt, done, null)
        }
    }

    private fun web(text: String, src: Lang, tgt: Lang, done: (String?, String?) -> Unit, earlier: String?) {
        Thread {
            try {
                val url = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=" + src.code +
                    "&tl=" + tgt.code + "&dt=t&q=" + URLEncoder.encode(text, "UTF-8")
                val c = URL(url).openConnection() as HttpURLConnection
                c.connectTimeout = 10000
                c.readTimeout = 10000
                c.setRequestProperty("User-Agent", "Mozilla/5.0")
                val body = c.inputStream.bufferedReader().readText()
                val arr = JSONArray(body).getJSONArray(0)
                val sb = StringBuilder()
                for (i in 0 until arr.length()) sb.append(arr.getJSONArray(i).getString(0))
                main.post { done(sb.toString(), null) }
            } catch (e: Exception) {
                main.post { done(null, e.message ?: earlier) }
            }
        }.start()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/Ui.kt" << '__REX_EOF__'
package com.rex.assistant

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.InputType
import android.view.Gravity
import android.widget.EditText
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

// Shared look for the sign-in, terms and help screens
object Ui {
    val BG = Color.parseColor("#0E2621")
    val CARD = Color.parseColor("#17372F")
    val GOLD = Color.parseColor("#C9A55C")
    val TEAL = Color.parseColor("#4B8573")
    val INK = Color.parseColor("#0E2621")
    val MUTED = Color.parseColor("#9DB3AC")

    fun dp(ctx: Context, v: Int): Int = (v * ctx.resources.displayMetrics.density).toInt()

    fun round(color: Int, radius: Float): GradientDrawable {
        val g = GradientDrawable()
        g.setColor(color)
        g.cornerRadius = radius
        return g
    }

    fun label(ctx: Context, s: String, size: Float = 15f, color: Int = Color.WHITE, bold: Boolean = false): TextView {
        val t = TextView(ctx)
        t.text = s
        t.textSize = size
        t.setTextColor(color)
        if (bold) t.setTypeface(t.typeface, Typeface.BOLD)
        return t
    }

    // kind: 0 plain text, 1 email, 2 password, 3 number
    fun input(ctx: Context, hint: String, kind: Int = 0): EditText {
        val e = EditText(ctx)
        e.hint = hint
        e.setHintTextColor(MUTED)
        e.setTextColor(Color.WHITE)
        e.setSingleLine(true)
        e.background = round(CARD, dp(ctx, 12).toFloat())
        e.setPadding(dp(ctx, 14), dp(ctx, 12), dp(ctx, 14), dp(ctx, 12))
        e.inputType = when (kind) {
            1 -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS
            2 -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            3 -> InputType.TYPE_CLASS_NUMBER
            else -> InputType.TYPE_CLASS_TEXT
        }
        return e
    }

    fun button(ctx: Context, label: String, onClick: () -> Unit): TextView {
        val t = label(ctx, label, 16f, INK, true)
        t.gravity = Gravity.CENTER
        t.setPadding(dp(ctx, 16), dp(ctx, 14), dp(ctx, 16), dp(ctx, 14))
        t.background = round(GOLD, dp(ctx, 26).toFloat())
        t.setOnClickListener { onClick() }
        return t
    }

    fun logo(ctx: Context, sizeDp: Int): ImageView {
        val v = ImageView(ctx)
        v.setImageResource(R.drawable.ic_launcher_foreground)
        v.layoutParams = LinearLayout.LayoutParams(dp(ctx, sizeDp), dp(ctx, sizeDp))
        return v
    }

    fun devCredit(ctx: Context): TextView = label(ctx, "DEVELOPED BY REX", 10f, MUTED)

    fun params(ctx: Context, top: Int = 0): LinearLayout.LayoutParams {
        val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        lp.topMargin = dp(ctx, top)
        return lp
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/VoiceLock.kt" << '__REX_EOF__'
package com.rex.assistant

import ai.picovoice.eagle.EagleProfiler
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper

// Learns your voice once. The result (a "voice profile") is stored encrypted on this phone only.
object VoiceLock {
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var cancelled = false

    fun cancel() {
        cancelled = true
    }

    fun enroll(ctx: Context, onProgress: (Int) -> Unit, onDone: (Boolean, String) -> Unit) {
        cancelled = false
        val app = ctx.applicationContext
        Thread {
            var profiler: EagleProfiler? = null
            var rec: AudioRecord? = null
            var ok = false
            var msg = ""
            try {
                val key = BuildConfig.PV_KEY
                if (key.isEmpty()) throw IllegalStateException("The Picovoice key is missing from this build.")
                profiler = EagleProfiler.Builder().setAccessKey(key).build(app)
                val frame = profiler.frameLength
                val minBuf = AudioRecord.getMinBufferSize(16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
                rec = AudioRecord(
                    MediaRecorder.AudioSource.MIC, 16000, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT, Math.max(minBuf, frame * 8)
                )
                if (rec.state != AudioRecord.STATE_INITIALIZED) throw IllegalStateException("The microphone is busy. Close other apps that use it.")
                rec.startRecording()
                val buf = ShortArray(frame)
                var pct = 0f
                val end = System.currentTimeMillis() + 120000
                while (!cancelled && pct < 100f && System.currentTimeMillis() < end) {
                    var read = 0
                    while (read < frame) {
                        val n = rec.read(buf, read, frame - read)
                        if (n <= 0) break
                        read += n
                    }
                    if (read < frame) break
                    pct = profiler.enroll(buf)
                    val shown = pct.toInt()
                    main.post { onProgress(shown) }
                }
                if (pct < 100f && !cancelled) pct = profiler.flush()
                if (pct >= 100f) {
                    val profile = profiler.export()
                    Secure.setProfile(app, profile.bytes)
                    profile.delete()
                    ok = true
                } else {
                    msg = if (cancelled) "Cancelled." else "I could not get enough clear speech. Please try again in a quiet place."
                }
            } catch (e: Exception) {
                msg = "Voice setup failed: " + e.message
            } finally {
                try {
                    rec?.stop()
                } catch (e: Exception) {
                }
                rec?.release()
                try {
                    profiler?.delete()
                } catch (e: Exception) {
                }
            }
            main.post { onDone(ok, msg) }
        }.start()
    }
}
__REX_EOF__
mkdir -p "app/src/main/java/com/rex/assistant"
cat > "app/src/main/java/com/rex/assistant/WakeService.kt" << '__REX_EOF__'
package com.rex.assistant

import ai.picovoice.eagle.Eagle
import ai.picovoice.eagle.EagleProfile
import ai.picovoice.porcupine.Porcupine
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import java.io.File

// Keeps listening for "Hey <name>" in the background (with a visible notification, as Android requires).
// If voice lock is on, the wake phrase only counts when it sounds like the owner.
class WakeService : Service() {

    companion object {
        const val ACTION_STOP = "com.rex.assistant.STOP"
        const val ACTION_PAUSE = "com.rex.assistant.PAUSE"
        const val ACTION_RESUME = "com.rex.assistant.RESUME"
        const val ACTION_RELOAD = "com.rex.assistant.RELOAD"
        private const val CH_LISTEN = "rex_listening"
        private const val CH_WAKE = "rex_wake"
        private const val ID_FG = 1
        private const val ID_WAKE = 2
        private const val RATE = 16000
        private const val VOICE_MATCH = 0.45f   // 0 to 1. Higher = stricter. Tune if it rejects you or accepts others.

        fun pause(ctx: Context) { send(ctx, ACTION_PAUSE) }
        fun resume(ctx: Context) { send(ctx, ACTION_RESUME) }
        fun reload(ctx: Context) { send(ctx, ACTION_RELOAD) }
        fun stop(ctx: Context) { send(ctx, ACTION_STOP) }

        private fun send(ctx: Context, action: String) {
            try {
                ctx.startService(Intent(ctx, WakeService::class.java).setAction(action))
            } catch (e: Exception) {
            }
        }
    }

    private val main = Handler(Looper.getMainLooper())
    @Volatile private var porcupine: Porcupine? = null
    @Volatile private var eagle: Eagle? = null
    @Volatile private var profile: EagleProfile? = null
    @Volatile private var loopOn = false
    @Volatile private var preparing = false
    private var loopThread: Thread? = null
    private var foreground = false
    private val watchdog = Runnable { resumeListening() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                shutdown()
                return START_NOT_STICKY
            }
            ACTION_PAUSE -> {
                if (!foreground) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                pauseListening()
                return START_STICKY
            }
            ACTION_RESUME -> {
                if (!foreground) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                resumeListening()
                return START_STICKY
            }
            ACTION_RELOAD -> {
                goForeground()
                releaseEngines()
                beginListening()
                return START_STICKY
            }
            else -> {
                goForeground()
                beginListening()
                return START_STICKY
            }
        }
    }

    override fun onDestroy() {
        main.removeCallbacks(watchdog)
        releaseEngines()
        super.onDestroy()
    }

    // ------------------------------------------------------------ notification

    private fun ensureChannels() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CH_LISTEN, "Rex listening", NotificationManager.IMPORTANCE_LOW))
        nm.createNotificationChannel(NotificationChannel(CH_WAKE, "Rex heard you", NotificationManager.IMPORTANCE_HIGH))
    }

    private fun notification(title: String, text: String): Notification {
        val open = PendingIntent.getActivity(this, 0, Intent(this, GateActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 3, Intent(this, WakeService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CH_LISTEN)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .addAction(0, "Turn off", stop)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    private fun listeningText(): String {
        val name = Prefs(this).agentName
        val lock = if (profile != null) " Voice lock is on." else ""
        return "Say “Hey $name” to start.$lock Tap to open."
    }

    private fun updateNotification(text: String) {
        val name = Prefs(this).agentName
        getSystemService(NotificationManager::class.java).notify(ID_FG, notification("$name is listening", text))
    }

    private fun goForeground() {
        if (foreground) return
        ensureChannels()
        val name = Prefs(this).agentName
        val n = notification("$name is listening", "Starting…")
        try {
            val type = if (Build.VERSION.SDK_INT >= 30) ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE else 0
            ServiceCompat.startForeground(this, ID_FG, n, type)
            foreground = true
        } catch (e: Exception) {
            stopSelf()
        }
    }

    // ------------------------------------------------------------ engines

    private fun wakeModelPath(key: String): String {
        val phrase = "hey " + Prefs(this).agentName.lowercase()
        val bundled = assets.list("") ?: emptyArray()
        if (phrase == "hey rex" && bundled.contains("hey-rex.ppn")) return "hey-rex.ppn"
        val f = File(filesDir, "wake_" + phrase.replace(Regex("[^a-z0-9]+"), "_") + ".ppn")
        if (!f.exists()) {
            main.post { updateNotification("Getting ready for “$phrase” (needs internet, one time)…") }
            Porcupine.trainWakeWordFromPhrase(key, f.absolutePath, "en", phrase)
        }
        return f.absolutePath
    }

    private fun fail(msg: String) {
        preparing = false
        loopOn = false
        main.post { updateNotification(msg) }
    }

    private fun beginListening() {
        if (porcupine != null) {
            startLoop()
            return
        }
        if (preparing) return
        preparing = true
        Thread {
            try {
                val key = BuildConfig.PV_KEY
                if (key.isEmpty()) {
                    fail("The wake-word key is missing from this build.")
                    return@Thread
                }
                val path = wakeModelPath(key)
                val p = Porcupine.Builder()
                    .setAccessKey(key)
                    .setKeywordPath(path)
                    .setSensitivity(0.7f)
                    .build(applicationContext)
                var e: Eagle? = null
                var prof: EagleProfile? = null
                val bytes = Secure.profileBytes(applicationContext)
                if (Prefs(applicationContext).voiceLock && bytes != null) {
                    e = Eagle.Builder().setAccessKey(key).build(applicationContext)
                    prof = EagleProfile(bytes)
                }
                porcupine = p
                eagle = e
                profile = prof
                preparing = false
                main.post { startLoop() }
            } catch (ex: Exception) {
                fail("Could not start wake-word listening: " + ex.message)
            }
        }.start()
    }

    private fun startLoop() {
        val p = porcupine ?: return
        if (loopOn) return
        loopOn = true
        val e = eagle
        val prof = profile
        val t = Thread { audioLoop(p, e, prof) }
        loopThread = t
        t.start()
        updateNotification(listeningText())
    }

    private fun stopLoop() {
        loopOn = false
        try {
            loopThread?.join(1500)
        } catch (e: InterruptedException) {
        }
        loopThread = null
    }

    // Reads the microphone, looks for the wake phrase, and (if voice lock is on) checks who said it.
    private fun audioLoop(p: Porcupine, e: Eagle?, prof: EagleProfile?) {
        val frame = p.frameLength
        val minBuf = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        var rec: AudioRecord? = null
        try {
            rec = AudioRecord(
                MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, Math.max(minBuf, frame * 8)
            )
            if (rec.state != AudioRecord.STATE_INITIALIZED) {
                fail("Could not open the microphone. Another app may be using it.")
                return
            }
            rec.startRecording()
            val ring = ShortArray(RATE * 3)   // the last 3 seconds of sound
            var pos = 0
            var filled = 0
            val buf = ShortArray(frame)
            while (loopOn) {
                var read = 0
                while (read < frame && loopOn) {
                    val n = rec.read(buf, read, frame - read)
                    if (n <= 0) break
                    read += n
                }
                if (read < frame) break
                for (i in 0 until frame) {
                    ring[pos] = buf[i]
                    pos = (pos + 1) % ring.size
                }
                filled = Math.min(ring.size, filled + frame)
                val idx = try { p.process(buf) } catch (ex: Exception) { -1 }
                if (idx >= 0) {
                    if (e == null || prof == null) {
                        loopOn = false
                        main.post { onWake() }
                        break
                    }
                    val score = ownerScore(e, prof, ring, pos, filled)
                    if (score >= VOICE_MATCH) {
                        loopOn = false
                        main.post { onWake() }
                        break
                    } else {
                        val s = "%.2f".format(score)
                        main.post {
                            updateNotification("Ignored a voice that does not match yours (score $s).")
                            main.postDelayed({ if (loopOn) updateNotification(listeningText()) }, 6000)
                        }
                    }
                }
            }
        } catch (ex: Exception) {
            fail("Listening stopped: " + ex.message)
        } finally {
            try {
                rec?.stop()
            } catch (ex: Exception) {
            }
            rec?.release()
        }
    }

    // How closely the last two seconds sound like the owner (0 to 1)
    private fun ownerScore(e: Eagle, prof: EagleProfile, ring: ShortArray, pos: Int, filled: Int): Float {
        val n = Math.min(filled, RATE * 2)
        val out = ShortArray(n)
        val start = (pos - n + ring.size) % ring.size
        for (i in 0 until n) out[i] = ring[(start + i) % ring.size]
        val step = e.minProcessSamples
        var best = 0f
        var i = 0
        try {
            while (i + step <= out.size) {
                val scores = e.process(out.copyOfRange(i, i + step), arrayOf(prof))
                if (scores != null && scores.isNotEmpty() && scores[0] > best) best = scores[0]
                i += step
            }
        } catch (ex: Exception) {
            return 0f
        }
        return best
    }

    private fun onWake() {
        val i = Intent(this, MainActivity::class.java)
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        i.putExtra("listen", true)
        try {
            startActivity(i)   // allowed in the background when "Display over other apps" is on
        } catch (e: Exception) {
        }
        // Backup if Android refuses to open the app: a tap-to-talk notification
        val pi = PendingIntent.getActivity(this, 1, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = NotificationCompat.Builder(this, CH_WAKE)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Rex heard you")
            .setContentText("Tap to talk")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setTimeoutAfter(15000)
            .build()
        getSystemService(NotificationManager::class.java).notify(ID_WAKE, n)
        main.removeCallbacks(watchdog)
        main.postDelayed(watchdog, 30000)   // if the app never takes over, start listening again
    }

    private fun pauseListening() {
        main.removeCallbacks(watchdog)
        stopLoop()
    }

    private fun resumeListening() {
        main.removeCallbacks(watchdog)
        getSystemService(NotificationManager::class.java).cancel(ID_WAKE)
        beginListening()
    }

    private fun releaseEngines() {
        stopLoop()
        try {
            porcupine?.delete()
        } catch (e: Exception) {
        }
        try {
            eagle?.delete()
        } catch (e: Exception) {
        }
        try {
            profile?.delete()
        } catch (e: Exception) {
        }
        porcupine = null
        eagle = null
        profile = null
        preparing = false
    }

    private fun shutdown() {
        main.removeCallbacks(watchdog)
        releaseEngines()
        if (foreground) stopForeground(Service.STOP_FOREGROUND_REMOVE)
        foreground = false
        stopSelf()
    }
}
__REX_EOF__
mkdir -p "app/src/main/res/drawable-nodpi"
base64 -d > "app/src/main/res/drawable-nodpi/ic_launcher_foreground.png" << '__REX_B64__'
iVBORw0KGgoAAAANSUhEUgAAAbAAAAGwCAYAAADITjAqAAAWfmNhQlgAABZ+anVtYgAAAB5qdW1k
YzJwYQARABCAAACqADibcQNjMnBhAAAAFlhqdW1iAAAAR2p1bWRjMm1hABEAEIAAAKoAOJtxA3Vy
bjpjMnBhOjVhOTYxY2U1LWI0MDktNGVhZi04ZDIzLTMzZTlhNWZmMWE2ZgAAAAOTanVtYgAAAClq
dW1kYzJhcwARABCAAACqADibcQNjMnBhLmFzc2VydGlvbnMAAAAAuGp1bWIAAABEanVtZGNib3IA
EQAQgAAAqgA4m3ETYzJwYS5pbmdyZWRpZW50LnYzAAAAABhjMnNoJ6wL8ZjDx6OO0kuwhB1ppAAA
AGxjYm9yo2lkYzpmb3JtYXRpaW1hZ2UvcG5namluc3RhbmNlSUR4LHhtcDppaWQ6MDUzY2MzNTkt
YTI2My00ZTJiLWE3NDktNjIzYjcxN2I2YmUxbHJlbGF0aW9uc2hpcGhwYXJlbnRPZgAAAeJqdW1i
AAAAQWp1bWRjYm9yABEAEIAAAKoAOJtxE2MycGEuYWN0aW9ucy52MgAAAAAYYzJzaAiILKp/Qxpr
pWiBt/JePmkAAAGZY2JvcqJnYWN0aW9uc4KiZmFjdGlvbmtjMnBhLm9wZW5lZGpwYXJhbWV0ZXJz
oWtpbmdyZWRpZW50c4GiY3VybHgtc2VsZiNqdW1iZj1jMnBhLmFzc2VydGlvbnMvYzJwYS5pbmdy
ZWRpZW50LnYzZGhhc2hYIO22JvVwQxfPw8nIC56RAGLTHeCkw+MZO4mW+ad7bp2MpGZhY3Rpb254
HWNvbS5hbnRocm9waWMuY2xhdWRlLnByb3ZpZGVkanBhcmFtZXRlcnOheB9jb20uYW50aHJvcGlj
Lm9yaWdpbi1jb25maWRlbmNlZ3Vua25vd25rZGVzY3JpcHRpb254ZkNsYXVkZSBwcm92aWRlZCB0
aGlzIGZpbGUgYXQgdGhlIHJlcXVlc3Qgb2YgYSB1c2VyIGFuZCBtYXkgaGF2ZSBjcmVhdGVkIG9y
IG1vZGlmaWVkIHRoZSBmaWxlIGNvbnRlbnRzLm1zb2Z0d2FyZUFnZW50oWRuYW1lZkNsYXVkZXJh
bGxBY3Rpb25zSW5jbHVkZWT1AAAAyGp1bWIAAABAanVtZGNib3IAEQAQgAAAqgA4m3ETYzJwYS5o
YXNoLmRhdGEAAAAAGGMyc2gPrgC6J6ShcPMuUbbH98zgAAAAgGNib3KlY2FsZ2ZzaGEyNTZjcGFk
TQAAAAAAAAAAAAAAAABkaGFzaFggzZamIgGAxx8WxPIsaglacDHfUU3B0iptNLzTUd8INmNkbmFt
ZW5qdW1iZiBtYW5pZmVzdGpleGNsdXNpb25zgaJlc3RhcnQYIWZsZW5ndGgZFooAAAI+anVtYgAA
ACdqdW1kYzJjbAARABCAAACqADibcQNjMnBhLmNsYWltLnYyAAAAAg9jYm9ypWNhbGdmc2hhMjU2
aXNpZ25hdHVyZXhNc2VsZiNqdW1iZj0vYzJwYS91cm46YzJwYTo1YTk2MWNlNS1iNDA5LTRlYWYt
OGQyMy0zM2U5YTVmZjFhNmYvYzJwYS5zaWduYXR1cmVqaW5zdGFuY2VJRHgseG1wOmlpZDoxNWY2
YWMxYy1lNGNkLTQ2NGMtOTkyMC03NWRiZjJmMDg1NzhyY3JlYXRlZF9hc3NlcnRpb25zg6JjdXJs
eC1zZWxmI2p1bWJmPWMycGEuYXNzZXJ0aW9ucy9jMnBhLmluZ3JlZGllbnQudjNkaGFzaFgg7bYm
9XBDF8/DycgLnpEAYtMd4KTD4xk7iZb5p3tunYyiY3VybHgqc2VsZiNqdW1iZj1jMnBhLmFzc2Vy
dGlvbnMvYzJwYS5hY3Rpb25zLnYyZGhhc2hYIO9McrYZPPAKYfsmDFffREYBjbUcvkdCMTHRg2xz
9te5omN1cmx4KXNlbGYjanVtYmY9YzJwYS5hc3NlcnRpb25zL2MycGEuaGFzaC5kYXRhZGhhc2hY
IIRTbAeT0mlGnQo+XCLlEuUQcanQKlxVof3TtKn3uG+3dGNsYWltX2dlbmVyYXRvcl9pbmZvo2Ru
YW1lb0FudGhyb3BpYyBGaWxlc2d2ZXJzaW9uZTEuMC4wa3NwZWNWZXJzaW9uZTIuNC4wAAAQOGp1
bWIAAAAoanVtZGMyY3MAEQAQgAAAqgA4m3EDYzJwYS5zaWduYXR1cmUAAAAQCGNib3LShFkCEqIB
JhghWQIKMIICBjCCAY2gAwIBAgIUQOWgCu7COdC+uIP6BkIFPWdVEwAwCgYIKoZIzj0EAwMwSTEX
MBUGA1UEChMOQW50aHJvcGljLCBQQkMxLjAsBgNVBAMTJUFudGhyb3BpYyBDb250ZW50IENyZWRl
bnRpYWxzIFJvb3QgQ0EwHhcNMjYwODA3MTg0MzU2WhcNMjgwODA2MTk0MzU2WjBEMRcwFQYDVQQK
Ew5BbnRocm9waWMsIFBCQzEpMCcGA1UEAxMgQW50aHJvcGljIENsYXVkZSBDb250ZW50IFNpZ25p
bmcwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAASYegpry1AYBRTVNL1CpTlbROnY3dey+UrsF9C3
phYrATN3ZHf93Mo8RQN0KOUuOn19P4oWNFWe5n2/She9N7eTo1gwVjAOBgNVHQ8BAf8EBAMCB4Aw
FQYDVR0lBA4wDAYKKwYBBAGD6F4CATAMBgNVHRMBAf8EAjAAMB8GA1UdIwQYMBaAFM5R4gSBTmRb
I/jjxM+aPpzB11zCMAoGCCqGSM49BAMDA2cAMGQCMDFzHRSeAXrSy1WOzkbhPZ6Km2wGTmZ/2gK1
8k8BQGXyqz88Rdrz6CTX9flAnYNVxgIwcF9c3fVhqmJKpi+UhasNUMko69cyX6STPfta3Q8EjyzD
jzoyrol46FP6VFHhvUcJoWNwYWRZDZ4AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD2WECmtQzxS8xHyeb4GroufLiEhaV2dwZC
YmkF5uaajrfSeOP0cffBYRBK5O3gXESi6OuwdSUVEr1NkvE2d1alf1R7tyAVlAAAvTxJREFUeNrs
vXm8ZFdVNrzW2vsMNd6pb/ftKT1nHklIQkIMkBiDCAgaBUUFRFQU9VWBF0URB/QTRBFBRRERXhDB
MEPCEBJCAiETmaee5+7bd67xnL33+v4451SdOlV1hx5Ip7Of/PLr23Wr71C19372s9az1gKwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
sLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCwsLCw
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
8esXBBGYIMjjW4QlCPIEF4QnzuNdhCXIE1oQ5HkgohIEeeIKgjxPRFCCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiC
IAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIAiCIDxW+f8gSIOWreNH0QAAAABJ
RU5ErkJggg==
__REX_B64__
mkdir -p "app/src/main/res/mipmap-anydpi-v26"
cat > "app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml" << '__REX_EOF__'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_bg" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
__REX_EOF__
mkdir -p "app/src/main/res/values"
cat > "app/src/main/res/values/colors.xml" << '__REX_EOF__'
<resources>
    <color name="bg">#0E2621</color>
    <color name="ic_bg">#0E2621</color>
</resources>
__REX_EOF__
mkdir -p "app/src/main/res/values"
cat > "app/src/main/res/values/strings.xml" << '__REX_EOF__'
<resources>
    <string name="app_name">Rex</string>
</resources>
__REX_EOF__
mkdir -p "app/src/main/res/values"
cat > "app/src/main/res/values/styles.xml" << '__REX_EOF__'
<resources>
    <style name="AppTheme" parent="Theme.AppCompat.NoActionBar">
        <item name="android:windowBackground">@color/bg</item>
        <item name="android:statusBarColor">@color/bg</item>
        <item name="android:navigationBarColor">@color/bg</item>
    </style>
</resources>
__REX_EOF__
mkdir -p "app/src/main/res/xml"
cat > "app/src/main/res/xml/network_security_config.xml" << '__REX_EOF__'
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="false">
        <trust-anchors>
            <certificates src="system" />
        </trust-anchors>
    </base-config>
</network-security-config>
__REX_EOF__
cat > "build.gradle.kts" << '__REX_EOF__'
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "1.9.25" apply false
}
__REX_EOF__
cat > "gradle.properties" << '__REX_EOF__'
org.gradle.jvmargs=-Xmx3g -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
android.nonTransitiveRClass=true
__REX_EOF__
base64 -d > "personal.keystore" << '__REX_B64__'
MIIKDgIBAzCCCbgGCSqGSIb3DQEHAaCCCakEggmlMIIJoTCCBagGCSqGSIb3DQEHAaCCBZkEggWV
MIIFkTCCBY0GCyqGSIb3DQEMCgECoIIFQDCCBTwwZgYJKoZIhvcNAQUNMFkwOAYJKoZIhvcNAQUM
MCsEFNxti/PkxeRjtwOJ1Yk/dforynI4AgInEAIBIDAMBggqhkiG9w0CCQUAMB0GCWCGSAFlAwQB
KgQQa6UeQtaGZ62qv/oT+ml+fwSCBNAyLSL26YllH4ZRrAVooBpMUFpO6SHTuiHUkBzKRCfzC6Dk
Vs9Q+agAQPYec3FlU/MNr1weznO+JU1sJmEc3VOgkaHpPUgI6TTlaKmIbLOd6nj4hNvPIxiPTU11
cyJniBQ8wUSFkW/CTVX/HA8N5OdMzgzLVKRkQvgSB8Ta1E8kKxFFWTz4dt7ekzsrvQo5RX5igKq2
wusOOKE/+rGEDyRYiPz25dHNrFohhVkMzsDcl7/dASb1TsBJWZu2y6ftVuyXKx/aLqwFDHnkihT9
sknThqoSFsJr7KFwJMdT5Y5EQIxRsxUdMky05DdVDc0MWlrxx06EG1Clmql5sqWSv9tEsZi5WD4t
2sMlGNDIFdPS+Jw9CPUeyxvl460jgwRKx4o9IbJQlsJukDsKCjALSTjKoPVqAcsMCg8stTuAKP+t
bgpEF/KdOBnJDv+UFCkB7K257Lm9wEv32x4m6qmuCjU9MCZe39X7NU77MzPypL6Wy6csmpkDS+ys
bj6YoBqXtl7Ey5oE181U2EABr9vqn0BufWVgaDZW0NGEVfWHw+jXbCB3kz3YkiyEGZuMO4+L0hsj
8SqUjfNvbPr6CU3EeJPhw2khqD+6+duUbo1vxSzrboWNEmItfsxh+2qmTz3Vxy/n+JtMkSbdutRS
CHrK2Wl7uj4lNS0xpdT1XVd5zkr75D0rZjGBZIz50ADgarUTHs7Ymdzu9ZFpRFQ2MPNNqguFMg4O
qmt1rcrVfYOUBOxHLliuaQFxETHp0yAEfad/e593s6Gi+ikSTo4swAnZAOzpYhaIAXFdXEueVjcQ
R1Fu3ij0fR4U08A36N8yh/flA+emcAmti+XTl6hKoGsPuLH79KjBP0YMEOVZGEtaiIzWsvoZ2qVX
ITAXVLFyrKOuCsTSpwM87LYpErf6d4cmpuwTiQrV7ywaim+qIF2pA5lz3BY5Hg+OsnlutBL0eZeO
ztqRogYqnvWbF42lcZmsdcLlXknVck0g/DQs5Av9Ou6CqCbenmpaqjRcUNi+A/1Qthirey8+OYaa
11mJqbgrhFkqX39TCfaM4faHfnO7qq08IQIe6cy+RkdKZrUn3Sk2+rTWR9Ifx1obULaMAoRZxJN/
8JQmWqPpQE/hb/iT6GG2IrfY6Sb3+HGvzjJQ3mnwDq0U1u6MdDKNdOpKLZBMJ+CPB3X7D/GUgoiy
QAJGFZR5hUoETjdl67mqwy7z8XvBZgjk+2dGZKhaGdyLlEOfonqWaH5SrClAR9Zv7B7K0n+cvjAV
ifbcwAuel5YF2y4NBmLx57X/12LTYqx3zhlcSprf780Nxnu71JKYk/WxcJqs6CxsElu1P7qbeaJv
SCYSQd09wtXAw7Bp/ogBqyXy7v0dLV4+Y6V7y5oomgNTD1i+xWYzhH2TQzdjmD/evmneHbQFKDsJ
zNGxC4hlwHBcoNFpWW+zHR72Fdw0cR/GCSraqIKOB7XndLwD/I4KOZc8/5P0cH7ZXjFnMeNKozEC
Cy+C0N/N6xdhcx1zBlmyLvkiro6gniHQxIjbtoMZ51A5RPqE9jACkbxYuB5YU7B/cDk8mTew37Oz
qbTSKBgIpJyrb83VTkeXLmNZsPM2n1AzcK/s1w6KGbb7R2sOU6fJcSqlcAlztw3Uw1Sx2Bml2NeL
XDE6MBUGCSqGSIb3DQEJFDEIHgYAcgBlAHgwIQYJKoZIhvcNAQkVMRQEElRpbWUgMTc5NzM5MjY1
MjIwNjCCA/EGCSqGSIb3DQEHBqCCA+IwggPeAgEAMIID1wYJKoZIhvcNAQcBMGYGCSqGSIb3DQEF
DTBZMDgGCSqGSIb3DQEFDDArBBRaNpJsaZ75/VSQNHmjdq82obIqmQICJxACASAwDAYIKoZIhvcN
AgkFADAdBglghkgBZQMEASoEEAYtLDqwan3HBIFrRBSHYduAggNgOCKTyGXrYGvYEw8GvG5Nt7dW
SLZTFvODIZuLnbKyxAwxrS2zWp16LxggqTb6z0S45qd/Su6Aoa51LzxVlrhN9rBUZ5+A/R4gcUry
TXvZo+gGgY8NQFkdcYR250+5loqbnyzhRT2uwQ2AH/MhaupvKYQQFifu6OMEz2pvC5t/KUikxgBx
E9VNE8o2mn8TYJAZus/TqekONz7H7s1y6MWpKtCC7E7yrOxyc3jEOMo4DCtTW+Do9gf3ul8WyQpF
HOHf0WmtiATVR/zulSogp362zg3GPh1Sd7DSdvQJen2o1iLjFQAtHYQtFjUXyhnVVicqS+ZvD201
a8bewv56jEMPTsoV/YjbOIui7pfPTUK3onNz3d9nO0Cg87qoKE6HesupjiNWxK6ZuHgthhM6d0jD
XuwaLTg4b56prwGSLSYZR2mFFLTCVyvfLHc5xwsTFewpVFphK4fb3FrldnrwY7lSuYUa2trRJsTH
wIZ3AI+D3AOenC4UN27EztFqn/4BRO75cBa4Y5Bk9U3WssdGwhWYxL42dsggwoMIYHhpZBoRnr/J
eM+axJt5lfjwrqeSbKNDRg8EsFSHPYUgngnZcbUJIFfLR1mj6rqrGicJF41XDXOwgMFxkf0Q/BXt
Ql2NGnC/FRYbjKcsH9X5SYBSJZHSSw/9uph6OZUBb52wrxNT/QnhVkrEkrOiURx7cmBaYHfRnUzj
s30xU5zzeEl6Lf/woK3yLWRyIDxTMofcKawrd0rbNlauUXfgqQoQ3D4IJhwAfijMdPx/j83nSX4t
SG2KEYXaDrDm2fMAFCy4DnvqMGwFca78HQSsTOXHoGmGQGBDhtV+hTlpNFmUNGcN9SCCf4HtVl2l
litQ44a3CR8kNat1hrl/uylVxfBIV1GJtaluOWff/+0lUpwqXYahIzwFBnujZYMX9a0IdjhDieSS
03bBIKwT5ZgpKVJzUpOkxtt4dgNXxSRY/q/xFnWGxi9ZVOapjAEDKeV/g1/TXSfkua+S4mSHSCHX
k7LfILswlzIzl80pPAovoeyIJpYQ6GGHBw1V9OlWNXRWbqbN6niYnKKKNg8pz/xw+EsewSAPhzkq
o5BGMdJPS6H+16AtvafzleNTaQF9v+kVoKRttn2Gvu9B6fz8jOTxArJIlrTHqdbqME0wMTANBglg
hkgBZQMEAgEFAAQgM6SfViTLwYtoqqxol4bA6lhCHJdI6oulkikSY3Aw6OIEFBrmBqlHTnC3odWz
cRiisae40+BKAgInEA==
__REX_B64__
cat > "settings.gradle.kts" << '__REX_EOF__'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "RexAssistant"
include(":app")
__REX_EOF__

echo ""
echo "DONE. Now save and upload it with these three commands:"
echo "  git add -A"
echo "  git commit -m \"Rex v3\""
echo "  git push"
echo "Then open your repo on github.com > Actions to watch the build (about 5 to 8 minutes)."
echo "The APK appears under Releases as rex.apk."
