package com.rocgrey.sleeptongshu.ui.opening

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.material.icons.filled.Layers
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowForward
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Circle
import androidx.compose.material.icons.filled.SelfImprovement
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.Quiz
import androidx.compose.material.icons.filled.VolumeOff
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** 与 iOS CanopyStory 一致的四个开场动画故事。 */
enum class CanopyStory(
    val title: String,
    val durationMs: Int,
) {
    BREATHING("聚散呼吸", 5200),
    CRADLE("摇篮入梦", 8200),
    YAWN("哈欠传染", 6600),
    WATER("水球落下", 9600),
}

private val CREAM = Color(0xFFF0DEBD)
private val INK_LINE = Color(0xFF101613)
private val LIGHT_BLOCK = Color(0xFF889079)

/** 与 iOS CanopyMotion.value 一致的关键帧插值。 */
private fun motion(t: Double, keys: List<Pair<Double, Double>>): Double {
    if (t <= keys.first().first) return keys.first().second
    for (i in 1 until keys.size) {
        if (t <= keys[i].first) {
            val a = keys[i - 1]
            val b = keys[i]
            val x = (t - a.first) / (b.first - a.first)
            val eased = x * x * (3 - 2 * x)
            return a.second + (b.second - a.second) * eased
        }
    }
    return keys.last().second
}

private val CRADLE_KEYS = listOf(
    0.0 to 0.0, 0.16 to 5.5, 0.34 to -4.5, 0.50 to 3.0,
    0.64 to -1.8, 0.76 to 0.9, 0.86 to -0.3, 1.0 to 0.0,
)
private val WATER_Y_KEYS = listOf(
    0.0 to -620.0, 0.04 to -620.0, 0.20 to 0.0, 0.26 to -14.0,
    0.32 to 0.0, 0.38 to -5.0, 0.44 to 0.0, 1.0 to 0.0,
)

@Composable
fun CanopyOpeningScreen(onFinish: (String?) -> Unit) {
    val palette = LocalSleepPalette.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val prefs = remember { context.getSharedPreferences("canopy_opening",0) }
    var story by remember { mutableStateOf(CanopyStory.entries.firstOrNull { it.name == prefs.getString("story",null) } ?: CanopyStory.BREATHING) }
    var sound by remember { mutableStateOf(prefs.getBoolean("sound",true)) }
    var choices by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var replay by remember { mutableStateOf(0) }
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    val phase by owner.lifecycle.currentStateFlow.collectAsState()
    val active = phase == androidx.lifecycle.Lifecycle.State.RESUMED
    val still = !android.animation.ValueAnimator.areAnimatorsEnabled()
    val progress = remember { androidx.compose.animation.core.Animatable(0f) }
    androidx.compose.runtime.LaunchedEffect(replay, active, choices) {
        if (!active || choices) return@LaunchedEffect
        progress.snapTo(0f)
        if (still) kotlinx.coroutines.delay(350) else progress.animateTo(1f, tween(story.durationMs, easing = androidx.compose.animation.core.LinearEasing))
        choices = true
    }
    DisposableEffect(replay, sound, active) {
        val track = if (active && sound) playOpeningTone() else null
        onDispose { track?.release() }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(palette.background, androidx.compose.ui.graphics.lerp(palette.background, palette.teal, .09f),palette.background))).safeDrawingPadding(),contentAlignment=Alignment.TopCenter) {
        val available = maxHeight
        val scroll = rememberScrollState()
        androidx.compose.runtime.LaunchedEffect(replay) { scroll.scrollTo(0) }
        Column(Modifier.widthIn(max=560.dp).fillMaxWidth().verticalScroll(scroll).heightIn(min=available).padding(horizontal=24.dp,vertical=18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.SpaceBetween) {
            Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
                Box {
                    androidx.compose.material3.TextButton(onClick={menu=true}) {
                        Icon(Icons.Filled.Layers,null,Modifier.size(19.dp));Spacer(Modifier.size(7.dp));Text(story.title,fontSize=15.sp)
                    }
                    androidx.compose.material3.DropdownMenu(expanded=menu,onDismissRequest={menu=false}) {
                        CanopyStory.entries.forEach { item ->
                            androidx.compose.material3.DropdownMenuItem(text={Text(item.title)},onClick={
                                story=item; prefs.edit().putString("story",item.name).apply(); choices=false; replay++;menu=false
                            })
                        }
                    }
                }
                Spacer(Modifier.weight(1f));TextButtonLight("跳过",palette) { onFinish(null) }
            }
            Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(14.dp)) {
                val sceneHeight by androidx.compose.animation.core.animateDpAsState(if(choices) minOf(180.dp,available*.21f) else minOf(350.dp,available*.46f),tween(300),label="scene")
                Canvas(Modifier.fillMaxWidth().height(sceneHeight).clipToBounds()) { drawStory(story,if (choices || still) .75 else progress.value.toDouble()) }
                Text("晚上好",fontSize=34.sp,lineHeight=42.sp,fontWeight=FontWeight.SemiBold,color=palette.ink)
                Text(if(choices) "今天想从哪里开始？" else "让每个夜晚，都被温柔接住",fontSize=17.sp,fontWeight=FontWeight.Medium,color=palette.muted,textAlign=TextAlign.Center)
                androidx.compose.animation.AnimatedVisibility(visible=choices,enter=androidx.compose.animation.fadeIn(tween(300)),exit=androidx.compose.animation.fadeOut(tween(100))) {
                    Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {
                        PurposeButton("了解睡眠",1,palette) { onFinish("classroom") }
                        PurposeButton("改善睡眠",3,palette) { onFinish("relax") }
                        PurposeButton("睡眠自测",2,palette) { onFinish("assessment") }
                    }
                }
            }
            Row(Modifier.fillMaxWidth().padding(top=12.dp),verticalAlignment=Alignment.CenterVertically) {
                androidx.compose.material3.TextButton(onClick={ sound=!sound; prefs.edit().putBoolean("sound",sound).apply() }) {
                    Icon(if(sound) Icons.Filled.VolumeOff else Icons.Filled.VolumeUp,null,Modifier.size(18.dp));Spacer(Modifier.size(6.dp));Text(if(sound) "关闭开场音" else "轻听开场音",fontSize=12.sp)
                }
                Spacer(Modifier.weight(1f))
                if (!choices) TextButtonLight("选择起点",palette) { choices=true }
            }
        }
    }
}

@Composable
internal fun CanopyIcon(kind:Int, purpose:Boolean=false, selected:Boolean=true) {
    Canvas(Modifier.size(if(purpose) 36.dp else 30.dp)) {
        val u=size.width/32f
        val base=if(selected) Color(0xff161e18) else Color(0xff465047)
        val main=Color(0xff81917b)
        fun block(x:Float,y:Float,w:Float,h:Float,r:Float,c:Color) = drawRoundRect(c,Offset(x*u,y*u),Size(w*u,h*u),CornerRadius(r*u))
        block(1f,1f,30f,30f,9f,base)
        when(kind) {
            0 -> { block(7f,7f,18f,18f,9f,main);block(14f,4f,14f,14f,7f,base);block(22f,8f,4f,4f,2f,CREAM) }
            1 -> { block(6f,7f,10f,18f,3f,main);block(18f,if(purpose) 11f else 9f,8f,if(purpose) 14f else 16f,3f,CREAM) }
            2 -> if(purpose) { drawArc(main,6f,281f,false,Offset(6.5f*u,6.5f*u),Size(19*u,19*u));drawCircle(CREAM,2.5f*u,Offset(23*u,9*u)) } else { block(6f,11f,20f,10f,4f,main);block(12f,6f,8f,20f,4f,CREAM) }
            3 -> if(purpose) { block(6f,14f,20f,12f,6f,main);block(11f,5f,10f,10f,5f,CREAM) } else rotate(-22.5f) { block(6f,8f,20f,7f,3.5f,main);block(9f,18f,14f,7f,3.5f,CREAM) }
            else -> { block(11f,5f,10f,10f,5f,CREAM);block(6f,18f,20f,9f,4.5f,main) }
        }
    }
}

@Composable
private fun PurposeButton(title:String, kind:Int, palette:com.rocgrey.sleeptongshu.ui.theme.SleepPalette,onClick:()->Unit) {
    androidx.compose.material3.Surface(onClick=onClick, shape=RoundedCornerShape(14.dp), color=palette.surface, border=androidx.compose.foundation.BorderStroke(1.dp,palette.line)) {
        Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically) {
            CanopyIcon(kind,purpose=true);Spacer(Modifier.size(12.dp))
            Text(title,Modifier.weight(1f),color=palette.teal,fontSize=16.sp,fontWeight=FontWeight.SemiBold)
            Icon(Icons.Filled.ArrowForward,null,Modifier.size(20.dp),tint=palette.teal)
        }
    }
}

@Composable
private fun TextButtonLight(label: String, palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette, onClick: () -> Unit) {
    Text(
        label,
        color = palette.teal,
        fontSize = 15.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(RoundedCornerShape(20.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
    )
}

/** 与 iOS CanopyStoryScene.draw 对应的四个故事绘制。 */
private fun DrawScope.drawStory(story: CanopyStory, p: Double) {
    val factor = min(size.width / 350f, size.height / 360f)
    val cx = size.width / 2f
    val cy = size.height / 2f

    fun block(x: Double, y: Double, width: Double, height: Double, angle: Double = 0.0, color: Color) {
        translate(cx + x.toFloat() * factor, cy + y.toFloat() * factor) {
            rotate(angle.toFloat()) {
                val w = width.toFloat() * factor
                val h = height.toFloat() * factor
                drawRoundRect(
                    color = color,
                    topLeft = Offset(-w / 2, -h / 2),
                    size = Size(w, h),
                    cornerRadius = CornerRadius(min(w, h) / 2),
                )
            }
        }
    }

    fun face(x: Double, y: Double, width: Double = 36.0, openness: Double = 0.0, tilt: Double = 0.0) {
        translate(cx + x.toFloat() * factor, cy + y.toFloat() * factor) {
            rotate(tilt.toFloat()) {
                val w = width.toFloat() * factor
                val stroke = 2.6f * factor
                for (s in listOf(-1.0, 1.0)) {
                    val eyeX = (s * w * 0.29).toFloat()
                    val path = Path()
                    if (openness > 0.15) {
                        path.moveTo(eyeX + (s * w * 0.12).toFloat(), (-4 - 4 * openness).toFloat() * factor)
                        path.lineTo(eyeX - (s * w * 0.1).toFloat(), -4f * factor)
                        path.lineTo(eyeX + (s * w * 0.12).toFloat(), (-4 + 4 * openness).toFloat() * factor)
                    } else {
                        path.moveTo(eyeX - w * 0.12f, -4f * factor)
                        path.quadraticTo(eyeX, -1f * factor, eyeX + w * 0.12f, -4f * factor)
                    }
                    drawPath(path, color = INK_LINE, style = androidx.compose.ui.graphics.drawscope.Stroke(width = stroke))
                }
                if (openness > 0.1) {
                    drawOval(
                        color = INK_LINE,
                        topLeft = Offset(-6f * factor, 1f * factor),
                        size = Size(12f * factor, (3 + 18 * openness).toFloat() * factor),
                    )
                } else {
                    val mouth = Path().apply {
                        moveTo(-4f * factor, 4f * factor)
                        quadraticTo(0f, 7f * factor, 4f * factor, 4f * factor)
                    }
                    drawPath(mouth, color = INK_LINE, style = androidx.compose.ui.graphics.drawscope.Stroke(width = 2.2f * factor))
                }
            }
        }
    }

    when (story) {
        CanopyStory.BREATHING -> {
            val breath = motion(p, listOf(0.0 to 0.0, 0.14 to 0.0, 0.4 to 1.0, 1.0 to 0.0))
            for (i in 0..2) {
                val dir = (i - 1).toDouble()
                val y = dir * (61 + 42 * breath - 26)
                block(0.0, y, 120 * (1.05 - 0.08 * breath), 48 * (0.9 + 0.2 * breath), dir * 7 * breath, if (i == 1) LIGHT_BLOCK else CREAM)
                face(0.0, y, width = 38.0, tilt = dir * 7 * breath)
            }
        }
        CanopyStory.CRADLE -> {
            val angle = motion(p, CRADLE_KEYS)
            block(0.0, 34.0, 200.0, 80.0, angle, CREAM)
            val shift = sin(Math.toRadians(angle)) * 90
            block(shift, -32.0, 70 + 8 * p, 70 - 8 * p, -angle * 1.4, LIGHT_BLOCK)
            face(shift, -30.0, width = 30.0, tilt = -angle * 1.4)
            face(0.0, 42.0, width = 40.0, tilt = angle)
        }
        CanopyStory.YAWN -> {
            val big = motion(p, listOf(0.0 to 0.0, 0.18 to 0.0, 0.4 to 1.0, 0.52 to 1.0, 0.68 to 0.0, 1.0 to 0.0))
            val small = motion(p - 1.2 / (story.durationMs / 1000.0), listOf(0.0 to 0.0, 0.18 to 0.0, 0.4 to 1.0, 0.52 to 1.0, 0.68 to 0.0, 1.0 to 0.0))
            block(-38.0, 0.0, 112 * (1 + 0.08 * big), 112 * (1 + 0.04 * big), -2.5 * big, CREAM)
            face(-38.0, 0.0, width = 46.0, openness = big)
            block(84.0, 28.0, 76 * (1 + 0.06 * small), 46 * (1 + 0.1 * small), 3 * small, LIGHT_BLOCK)
            face(84.0, 27.0, width = 28.0, openness = small)
        }
        CanopyStory.WATER -> {
            val y = motion(p, WATER_Y_KEYS)
            val sx = motion(p, listOf(0.0 to 0.72, 0.2 to 1.06, 0.26 to 0.955, 0.32 to 1.03, 0.38 to 0.985, 0.44 to 1.012, 1.0 to 1.0))
            val sy = motion(p, listOf(0.0 to 1.3, 0.2 to 0.88, 0.26 to 1.07, 0.32 to 0.96, 0.38 to 1.01, 0.44 to 0.992, 1.0 to 1.0))
            val w = min(size.width * 0.94f, 330 * factor) * sx.toFloat()
            val h = 188 * factor * sy.toFloat()
            val left = cx - w / 2
            val bottom = cy + 105 * factor + y.toFloat() * factor
            val slosh = (sin(p * 18) * exp(-p * 4) * 18 * factor).toFloat()
            val water = Path().apply {
                moveTo(left, bottom)
                lineTo(left, bottom - h * 0.45f)
                cubicTo(left, bottom - h * 1.35f + slosh, left + w, bottom - h * 1.35f - slosh, left + w, bottom - h * 0.45f)
                lineTo(left + w, bottom)
                close()
            }
            drawPath(water, color = CREAM)
            face(0.0, 25 + y / max(factor.toDouble(), 0.01), width = 42.0)
        }
    }
}

/** 生成约 10 秒五声音阶开场音（与 iOS CanopyOpeningTone 相同音高与包络）。 */
private fun playOpeningTone(): AudioTrack? = try {
    val rate = 16000
    val count = rate * 10
    val notes = doubleArrayOf(392.0, 523.25, 587.33, 783.99, 659.25, 523.25)
    val pcm = ShortArray(count)
    for (i in 0 until count) {
        val t = i.toDouble() / rate
        var v = 0.0
        for (n in 0 until 18) {
            val age = t - n * 0.55
            if (age >= 0 && age < 1.4) {
                val envelope = min(1.0, age / 0.08) * (1 - age / 1.4).pow(2)
                v += sin(2 * Math.PI * notes[n % 6] * age) * envelope * 0.035
                if (n % 3 == 0) v += sin(2 * Math.PI * notes[n % 6] / 2 * age) * envelope * 0.018
            }
        }
        val fade = min(1.0, t / 0.1) * min(1.0, (10 - t) / 0.4)
        pcm[i] = (max(-1.0, min(1.0, v * fade)) * 32767).toInt().toShort()
    }
    val bufSize = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
    val track = AudioTrack(
        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build(),
        AudioFormat.Builder().setSampleRate(rate)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build(),
        maxOf(bufSize, pcm.size * 2),
        AudioTrack.MODE_STATIC,
        AudioManager.AUDIO_SESSION_ID_GENERATE,
    )
    track.write(pcm, 0, pcm.size)
    track.setVolume(0.42f)
    track.play()
    track
} catch (_: Throwable) {
    null
}
