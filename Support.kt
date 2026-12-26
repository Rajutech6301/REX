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
