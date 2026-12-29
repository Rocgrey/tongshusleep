package com.rocgrey.sleeptongshu.ui.classroom

import android.media.*
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.rocgrey.sleeptongshu.core.audio.WhiteNoisePlayer
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import kotlinx.coroutines.delay
import kotlin.math.*

private class BreathCue {
    var speech: TextToSpeech? = null
    var ready by mutableStateOf(false)
    var audio: AudioTrack? = null
    fun stop() { speech?.stop(); audio?.release(); audio = null }
    fun speak(text: String, volume: Float): Boolean {
        val options = android.os.Bundle().apply { putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME,volume) }
        return ready && speech?.speak(text,TextToSpeech.QUEUE_FLUSH,options,text)==TextToSpeech.SUCCESS
    }
    fun chime(index: Int, volume: Float) {
        runCatching {
            audio?.release()
            val f = listOf(523.25,659.25,392.0)[index]
            val pcm = ShortArray(17640) { i ->
                val t = i/22050.0
                val a = 2*PI*f*t
                (8500*(sin(a)+.18*sin(2*a))*min(1.0,t*45)*exp(-6*t)).toInt().toShort()
            }
            val track = AudioTrack.Builder().setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(22050).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.size*2).build()
            audio=track
            track.write(pcm,0,pcm.size); track.setVolume(volume); track.play()
        }
    }
}

@Composable fun BreathingScreen() {
    val context = LocalContext.current
    val palette = LocalSleepPalette.current
    val prefs = remember { context.getSharedPreferences("breath",0) }
    val cue = remember { BreathCue() }
    var cycles by rememberSaveable { mutableStateOf(16) }
    var elapsed by rememberSaveable { mutableStateOf(0L) }
    var running by remember { mutableStateOf(false) }
    var preparing by remember { mutableStateOf(false) }
    var voice by remember { mutableStateOf(prefs.getBoolean("voice",true)) }
    var tones by remember { mutableStateOf(prefs.getBoolean("tones",true)) }
    var volume by remember { mutableStateOf(prefs.getFloat("volume",.45f)) }
    val reduce = !android.animation.ValueAnimator.areAnimatorsEnabled()
    val total = 19000L*cycles
    val done = elapsed >= total
    val t = elapsed%19000L
    val phase = if (t<4000) 0 else if (t<11000) 1 else 2
    val label = listOf("吸气","屏息","呼气")[phase]
    val seconds = listOf(4,11,19)[phase]-t/1000
    fun pause() { running=false; preparing=false; cue.stop() }
    DisposableEffect(Unit) {
        cue.speech = TextToSpeech(context.applicationContext) { result ->
            if (result==TextToSpeech.SUCCESS) {
                cue.ready = (cue.speech?.setLanguage(java.util.Locale.SIMPLIFIED_CHINESE) ?: -1) >= 0
                cue.speech?.setSpeechRate(.85f)
            }
        }
        onDispose { cue.stop(); cue.speech?.shutdown(); cue.speech=null }
    }
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_PAUSE) { pause() }
    LaunchedEffect(voice,tones,volume) {
        prefs.edit().putBoolean("voice",voice).putBoolean("tones",tones).putFloat("volume",volume).apply()
    }
    LaunchedEffect(preparing) {
        if (!preparing) return@LaunchedEffect
        if (cue.speak("把呼吸，慢慢交给自己。",volume)) {
            delay(350)
            val end=SystemClock.elapsedRealtime()+8000
            while (cue.speech?.isSpeaking==true && SystemClock.elapsedRealtime()<end) delay(50)
        }
        if (preparing) { preparing=false; running=true }
    }
    LaunchedEffect(running) {
        if (!running) return@LaunchedEffect
        val start = SystemClock.elapsedRealtime()-elapsed
        while (running) {
            elapsed = (SystemClock.elapsedRealtime()-start).coerceIn(0L,total)
            if (elapsed==total) { pause(); break }
            delay(if (reduce) 100L else 32L)
        }
    }
    LaunchedEffect(running,phase,voice,tones) {
        if (running && !done) {
            cue.stop()
            if (tones) cue.chime(phase,volume)
            if (voice) cue.speak(label,volume)
        }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(15.dp)) {
        Text("4-7-8 呼吸",style=MaterialTheme.typography.titleMedium,color=palette.ink)
        Text("把呼吸，慢慢交给自己",style=MaterialTheme.typography.headlineSmall,color=palette.ink)
        Text(if(preparing) "听完开场语，再一起吸气" else "跟随声音，也跟随自己的节奏",color=palette.muted)
        Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            listOf(4,8,16).forEach { n -> FilterChip(cycles==n,{cycles=n;elapsed=0},{Text(if(n==16) "16 轮 · 约 5 分钟" else "$n 轮")},enabled=!running && !preparing) }
        }
        Box(Modifier.padding(vertical=12.dp).size(230.dp),contentAlignment=Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                val r=size.minDimension/2
                repeat(3) { drawCircle(palette.mint.copy(alpha=.04f+it*.025f),r-it*14.dp.toPx(),style=Stroke(1.dp.toPx())) }
                drawCircle(Color(0x40E38F80),r,style=Stroke(20.dp.toPx()))
                val fraction = when { reduce -> if (phase==2) 0f else 1f; phase==0 -> t/4000f; phase==1 -> 1f; else -> (19000-t)/8000f }
                val eased = (.5-.5*cos(PI*fraction)).toFloat()
                drawCircle(Color(0x55B7A6DA),r*(.62f+.33f*eased))
            }
            Column(horizontalAlignment=Alignment.CenterHorizontally) {
                Text(if(done) "已完成" else if(preparing) "准备" else label,style=MaterialTheme.typography.headlineLarge,color=palette.ink)
                Text(if(done) "好好休息" else if(preparing) "放松肩膀" else seconds.toString(),style=MaterialTheme.typography.headlineMedium,color=palette.ink)
            }
        }
        LinearProgressIndicator(progress={elapsed.toFloat()/total},modifier=Modifier.fillMaxWidth(.88f),color=Color(0xFF9480B9))
        Text("吸气 4 秒    屏息 7 秒    呼气 8 秒",color=palette.muted)
        Row(horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Button(onClick={ if(running || preparing) pause() else {
                WhiteNoisePlayer.stop()
                if(done) elapsed=0
                if(elapsed==0L && voice && cue.ready) preparing=true else running=true
            } }) { Text(if(running || preparing) "暂停" else if(elapsed>0 && !done) "继续" else "开始") }
            OutlinedButton(onClick={pause();elapsed=0}) { Text("结束") }
        }
        Row(verticalAlignment=Alignment.CenterVertically) { Text("轻声语音引导",Modifier.weight(1f),color=palette.ink); Switch(voice,{voice=it;if(preparing) pause()}) }
        if (voice && !cue.ready) Text("中文语音暂不可用，请跟随画面练习",color=palette.muted)
        Row(verticalAlignment=Alignment.CenterVertically) { Text("阶段提示音",Modifier.weight(1f),color=palette.ink); Switch(tones,{tones=it}) }
        Row(verticalAlignment=Alignment.CenterVertically) { Slider(volume,{volume=it},Modifier.weight(1f),valueRange=.1f..1f); TextButton(onClick={cue.chime(phase,volume)}) { Text("试听") } }
        Text("量力而行，不适时停止",color=palette.muted)
    }
}
