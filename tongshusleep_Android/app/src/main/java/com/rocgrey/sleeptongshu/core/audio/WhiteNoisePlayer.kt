package com.rocgrey.sleeptongshu.core.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.Locale

/**
 * 白噪音播放器（对应 iOS WhiteNoisePlayer）：
 * - 共享本地录音和两种离线合成噪声
 * - MediaPlayer 循环播放 + 音频焦点（保持播放）
 * - 定时停止（5/15/30/45/60/90 分钟），最后 10 秒线性渐弱
 */
object WhiteNoisePlayer {

    private const val SAMPLE_RATE = 22050
    private const val WAVE_SECONDS = 32
    private const val TICK_MS = 200L
    private const val FADE_SECONDS = 10.0

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying

    /** 剩余秒数；null 表示不限时（持续播放）。 */
    private val _remainingSeconds = MutableStateFlow<Int?>(null)
    val remainingSeconds: StateFlow<Int?> = _remainingSeconds

    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var focusRequest: AudioFocusRequest? = null
    private var audioManager: AudioManager? = null
    private var totalSeconds: Int? = null
    private var elapsedMs: Double = 0.0
    private var fading = false
    private var deadline = 0L
    private var smartDeadline = Long.MAX_VALUE
    private var listeningSince = 0L
    private var listenId: String? = null
    private val sdk = com.rocgrey.sleeptongshu.core.ble.IwownSdkManager
    private val _smart = MutableStateFlow(false)
    val smart: StateFlow<Boolean> = _smart
    private val _smartStatus = MutableStateFlow("")
    val smartStatus: StateFlow<String> = _smartStatus
    private val _duration = MutableStateFlow(30)
    val duration: StateFlow<Int> = _duration
    fun configure(context: Context, enabled: Boolean? = null) {
        val prefs = context.getSharedPreferences("noise_timer",0)
        if (enabled != null) prefs.edit().putBoolean("smart",enabled).apply()
        _smart.value = enabled ?: prefs.getBoolean("smart",false)
        if (enabled != null) { listenId=null; smartDeadline=Long.MAX_VALUE; _smartStatus.value="" }
    }
    private fun resetTimer(minutes: Int?) {
        _duration.value=minutes ?: 30
        totalSeconds=minutes?.times(60)
        deadline=totalSeconds?.let { android.os.SystemClock.elapsedRealtime()+it*1000L } ?: Long.MAX_VALUE
        smartDeadline=Long.MAX_VALUE; listenId=null; _smartStatus.value=""
        _remainingSeconds.value=totalSeconds
    }
    private fun updateListener() {
        if (!_smart.value || !_isPlaying.value || smartDeadline!=Long.MAX_VALUE) return
        val id=if (sdk.connectionState.value in setOf("connected","syncing")) sdk.currentDeviceId().takeUnless { it=="iwown-unknown" } else null
        if (id!=listenId) { listenId=id; listeningSince=System.currentTimeMillis() }
        _smartStatus.value=if (id==null) "未连接支持的设备，按定时停止" else "等待本次睡眠分期，信号不足时按定时停止"
    }
    fun observeStages(device:String, segments:List<com.rocgrey.sleeptongshu.core.sleep.SleepSegment>) {
        handler.post {
            updateListener()
            if (!_isPlaying.value || !_smart.value || listenId!=device || smartDeadline!=Long.MAX_VALUE) return@post
            val now=System.currentTimeMillis()
            var first=0L; var end=0L
            for (s in segments.sortedBy { it.start }) {
                val a=maxOf(listeningSince,s.start); val b=minOf(now,s.end)
                if (b<=a) continue
                if (s.stageEnum.name !in setOf("LIGHT","DEEP","REM")) { first=0L;end=0L;continue }
                if (a>end) first=a
                end=maxOf(end,b)
            }
            if (first>0 && end-first>=300000L && now-end<=60000L) {
                smartDeadline=android.os.SystemClock.elapsedRealtime()+180000L
                _smartStatus.value="已收到连续睡眠分期，声音正在渐弱"
            }
        }
    }

    private val tick = object : Runnable {
        override fun run() {
            val total = totalSeconds
            if (player == null) return
            updateListener()
            val now=android.os.SystemClock.elapsedRealtime()
            val remaining = if (total==null && smartDeadline==Long.MAX_VALUE) null else (minOf(deadline,smartDeadline)-now)/1000.0
            _remainingSeconds.value = remaining?.let { kotlin.math.ceil(it.coerceAtLeast(0.0)).toInt() }
            val fraction = minOf((deadline-now)/10000.0,(smartDeadline-now)/180000.0).coerceIn(0.0,1.0).toFloat()
            val gain = volume.value * fraction * ((now - started) / 1200f).coerceIn(0f,1f)
            player?.setVolume(gain,gain)
            if (remaining != null && remaining <= 0.0) {
                stop()
                return
            }
            handler.postDelayed(this, TICK_MS)
        }
    }

    val selected = MutableStateFlow(0)
    val volume = MutableStateFlow(.35f)
    val error = MutableStateFlow("")
    val loading = MutableStateFlow(false)
    private var generation = 0L
    private var started = 0L
    private val focusListener = AudioManager.OnAudioFocusChangeListener { if (it < 0) pause() }
    fun pause() {
        if (loading.value) { stop(); return }
        if (_isPlaying.value) player?.pause()
        _isPlaying.value = false
        listenId = null
    }
    fun resume() {
        val mp = player ?: return
        started = android.os.SystemClock.elapsedRealtime()
        if (started >= minOf(deadline,smartDeadline)) { stop(); return }
        if (audioManager?.requestAudioFocus(focusRequest ?: return) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            error.value = "暂时无法获得音频焦点"; return
        }
        mp.setVolume(0f,0f)
        mp.start()
        _isPlaying.value = true
        error.value = ""
    }
    fun changeDuration(minutes: Int) {
        if (player == null) { _duration.value = minutes; return }
        val previous = smartDeadline
        resetTimer(minutes)
        smartDeadline = previous
    }
    fun start(context: Context, minutes: Int?, id: Int = selected.value) {
        stop()
        val token = generation
        selected.value = id
        loading.value = true
        error.value = ""
        val app = context.applicationContext
        scope.launch {
            try {
                val wave = if (id >= 22) kotlinx.coroutines.withContext(Dispatchers.IO) { waveFile(app,id) } else null
                if (token != generation) return@launch
                val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
                audioManager = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setAudioAttributes(attrs).setOnAudioFocusChangeListener(focusListener).build()
                val mp = MediaPlayer()
                player = mp
                mp.setAudioAttributes(attrs)
                if (wave != null) mp.setDataSource(wave.absolutePath)
                else app.assets.openFd("SleepAudio/sleep-" + id.toString().padStart(2,'0') + ".m4a").use {
                    mp.setDataSource(it.fileDescriptor,it.startOffset,it.length)
                }
                mp.isLooping = true
                mp.setOnErrorListener { _,_,_ -> if (token == generation) fail(); true }
                mp.setOnPreparedListener {
                    if (token == generation) {
                        loading.value = false
                        resetTimer(minutes)
                        runCatching { resume(); handler.post(tick) }.onFailure { fail() }
                    }
                }
                mp.prepareAsync()
            } catch (_: Exception) { if (token == generation) fail() }
        }
    }
    private fun fail() { stop(); error.value = "声音加载失败，请重试" }
    fun stop() {
        generation++
        loading.value = false
        releasePlayer()
    }

    private fun releasePlayer() {
        handler.removeCallbacks(tick)
        try {
            player?.stop()
        } catch (_: Exception) {
        }
        player?.release()
        player = null
        val manager = audioManager
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            focusRequest?.let { manager?.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            manager?.abandonAudioFocus(focusListener)
        }
        focusRequest = null
        audioManager = null
        listenId=null; smartDeadline=Long.MAX_VALUE; _smartStatus.value=""
        totalSeconds = null
        elapsedMs = 0.0
        fading = false
        _isPlaying.value = false
        _remainingSeconds.value = null
    }

    @Synchronized private fun waveFile(context: Context, id: Int): File {
        val file = File(context.cacheDir, "grove-$id.wav")
        if (file.length() != 44L + SAMPLE_RATE * WAVE_SECONDS * 2) writeWave(file,id)
        return file
    }
    private fun writeWave(file: File, id: Int) {
        val samples = SAMPLE_RATE * WAVE_SECONDS
        val dataSize = samples * 2 // 16-bit mono
        DataOutputStream(FileOutputStream(file)).use { out ->
            // RIFF header
            out.writeBytes("RIFF")
            out.writeIntLe(36 + dataSize)
            out.writeBytes("WAVE")
            out.writeBytes("fmt ")
            out.writeIntLe(16)
            out.writeShortLe(1) // PCM
            out.writeShortLe(1) // mono
            out.writeIntLe(SAMPLE_RATE)
            out.writeIntLe(SAMPLE_RATE * 2) // byte rate
            out.writeShortLe(2) // block align
            out.writeShortLe(16) // bits per sample
            out.writeBytes("data")
            out.writeIntLe(dataSize)
            val rng = java.util.Random(id.toLong())
            val poles = doubleArrayOf(.99886,.99332,.969,.8665,.55,-.7616)
            val weights = doubleArrayOf(.0555179,.0750759,.153852,.3104856,.5329522,-.016898)
            val pink = DoubleArray(7)
            var deep = 0.0
            var mid = 0.0
            repeat(samples) { i ->
                val w = rng.nextDouble()*2-1
                deep += .021*(w-deep)
                mid += .14*(w-mid)
                val value = if (id == 22) {
                    for (j in poles.indices) pink[j] = poles[j]*pink[j]+w*weights[j]
                    val mix = pink.sum()+w*.5362
                    pink[6] = w*.115926
                    mix*.08 + mid*.12
                } else deep*2
                val edge = minOf(i,samples-1-i,220)/220.0
                out.writeShortLe((value * 16000 * edge).toInt().coerceIn(-32768,32767) and 65535)
            }
        }
    }

    private fun DataOutputStream.writeIntLe(value: Int) {
        write(value and 0xFF)
        write((value shr 8) and 0xFF)
        write((value shr 16) and 0xFF)
        write((value shr 24) and 0xFF)
    }

    private fun DataOutputStream.writeShortLe(value: Int) {
        write(value and 0xFF)
        write((value shr 8) and 0xFF)
    }

    fun formatRemaining(seconds: Int): String {
        val m = seconds / 60
        val s = seconds % 60
        return String.format(Locale.US, "%02d:%02d", m, s)
    }
}
