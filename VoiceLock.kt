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
