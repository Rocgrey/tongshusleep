package com.rocgrey.sleeptongshu.ui.opening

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
import androidx.compose.material.icons.filled.SpeakerOff
import androidx.compose.material.icons.filled.Speaker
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

private val CREAM = Color(0xFFFDF9EE)
private val INK_LINE = Color(0xFF24383E)
private val LIGHT_BLOCK = Color(0xFFDCE8E6)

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

/**
 * 与 iOS CanopyOpeningView 对齐的开机开场页。
 * 显示「晚上好」品牌标题、柔和动画场景、开场音与进入按钮。
 */
@Composable
fun CanopyOpeningScreen(
    needsOnboarding: Boolean = false,
    onFinish: (String?) -> Unit,
) {
    val palette = LocalSleepPalette.current
    var story by remember { mutableStateOf(CanopyStory.BREATHING) }
    var soundOn by remember { mutableStateOf(true) }
    // 与 iOS 一致：每次启动先播动画(step=-1)，播完自动进入引导或目的选择
    var step by remember { mutableStateOf(-1) }

    androidx.compose.runtime.LaunchedEffect(story, needsOnboarding) {
        if (step != -1) return@LaunchedEffect
        kotlinx.coroutines.delay(story.durationMs.toLong())
        if (step == -1) step = if (needsOnboarding) 0 else 2
    }

    val infinite = rememberInfiniteTransition(label = "canopy")
    val progress by infinite.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = story.durationMs),
        ),
        label = "storyProgress",
    )

    // 开场五声音阶（与 iOS CanopyOpeningTone 一致的音高序列）
    DisposableEffect(story, soundOn) {
        val player = if (soundOn) playOpeningTone() else null
        onDispose { player?.release() }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background),
    ) {
        // 柔和径向光斑（对齐 iOS CanopyBackdrop 氛围）
        Canvas(modifier = Modifier.fillMaxSize()) {
            val p = palette
            val side = max(size.width, size.height) * 1.15f
            val spots = listOf(
                Offset(size.width * 0.0f, size.height * 0.05f) to p.mint,
                Offset(size.width * 0.7f, size.height * 0.45f) to p.teal,
                Offset(size.width * 0.25f, size.height * 0.95f) to p.rose,
            )
            spots.forEach { (center, tint) ->
                drawCircle(
                    color = tint.copy(alpha = 0.14f),
                    radius = side / 2,
                    center = center,
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 24.dp, vertical = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 顶部：故事切换 + 跳过
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = story.title,
                    color = palette.ink,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(20.dp))
                        .background(palette.surface)
                        .clickable {
                            val next = CanopyStory.entries[(story.ordinal + 1) % CanopyStory.entries.size]
                            story = next
                            step = -1
                        }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                )
                Text(
                    text = "跳过",
                    color = palette.muted,
                    fontSize = 14.sp,
                    modifier = Modifier
                        .clip(RoundedCornerShape(20.dp))
                        .clickable { onFinish(null) }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                )
            }

            Spacer(Modifier.weight(1f))

            // 中央动画场景（对齐 iOS CanopyStoryScene）
            if (step < 0) {
                Canvas(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(320.dp),
                ) {
                    drawStory(story, progress.toDouble())
                }
            } else {
                Box(
                    modifier = Modifier
                        .size(if (step == 0) 150.dp else 100.dp)
                        .clip(CircleShape)
                        .background(palette.teal.copy(alpha = 0.18f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = when (step) {
                            0 -> Icons.Filled.School
                            else -> Icons.Filled.SelfImprovement
                        },
                        contentDescription = null,
                        tint = palette.teal,
                        modifier = Modifier.size(if (step == 0) 64.dp else 44.dp),
                    )
                }
            }

            Spacer(Modifier.height(24.dp))

            Text(
                text = "晚上好",
                color = palette.ink,
                fontSize = 34.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(8.dp))
            Text(
                text = when (step) {
                    1 -> "选一份今晚的声音"
                    2 -> "你今天，想从哪里开始？"
                    else -> "让每个夜晚，都被温柔接住"
                },
                color = palette.muted,
                fontSize = 16.sp,
                textAlign = TextAlign.Center,
            )

            Spacer(Modifier.height(16.dp))

            // 引导步骤指示器
            if (step >= 0) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    (0..2).forEach { i ->
                        Box(
                            modifier = Modifier
                                .size(
                                    width = if (i == step) 28.dp else 8.dp,
                                    height = 5.dp,
                                )
                                .clip(RoundedCornerShape(3.dp))
                                .background(if (i == step) palette.teal else palette.line),
                        )
                    }
                }
                Spacer(Modifier.height(16.dp))
                when (step) {
                    0 -> Text(
                        "每天留一点时间，认识睡眠，也放松自己。",
                        color = palette.muted,
                        fontSize = 14.sp,
                        textAlign = TextAlign.Center,
                    )
                    1 -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("晚安白噪音", "雨夜轻眠", "林间晚风").forEach { label ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(palette.surface)
                                    .padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(label, color = palette.ink, fontSize = 15.sp, modifier = Modifier.weight(1f))
                                Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = palette.teal)
                            }
                        }
                    }
                    2 -> Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        PurposeButton("了解睡眠", Icons.Filled.School, palette) { onFinish("classroom") }
                        PurposeButton("改善睡眠", Icons.Filled.SelfImprovement, palette) { onFinish("relax") }
                        PurposeButton("睡眠自测", Icons.Filled.Quiz, palette) { onFinish("assessment") }
                    }
                }
                if (step < 2) {
                    Spacer(Modifier.height(12.dp))
                    Button(
                        onClick = { step += 1 },
                        colors = ButtonDefaults.buttonColors(containerColor = palette.teal),
                        shape = RoundedCornerShape(24.dp),
                    ) {
                        Text("继续", color = Color.White)
                    }
                }
            }

            Spacer(Modifier.weight(1f))

            // 底部：开场音开关 + 进入
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                IconButton(onClick = { soundOn = !soundOn }) {
                    Icon(
                        imageVector = if (soundOn) Icons.Filled.Speaker else Icons.Filled.SpeakerOff,
                        contentDescription = if (soundOn) "关闭开场音" else "轻听开场音",
                        tint = palette.muted,
                    )
                }
                if (step < 0) {
                    Button(
                        onClick = { step = if (needsOnboarding) 0 else 2 },
                        colors = ButtonDefaults.buttonColors(containerColor = palette.teal),
                        shape = RoundedCornerShape(24.dp),
                    ) {
                        Text("进入", color = Color.White)
                        Spacer(Modifier.size(6.dp))
                        Icon(Icons.Filled.ArrowForward, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                    }
                } else {
                    TextButtonLight("直接进入", palette) { onFinish(null) }
                }
            }
        }
    }
}

@Composable
private fun PurposeButton(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(palette.surface)
            .clickable(onClick = onClick)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = palette.teal, modifier = Modifier.size(22.dp))
        Spacer(Modifier.size(12.dp))
        Text(title, color = palette.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        Icon(Icons.Filled.ArrowForward, contentDescription = null, tint = palette.teal, modifier = Modifier.size(18.dp))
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
                        path.quadraticTo(Offset(eyeX, -1f * factor), Offset(eyeX + w * 0.12f, -4f * factor))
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
                        quadraticTo(Offset(0f, 7f * factor), Offset(4f * factor, 4f * factor))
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
            val slosh = sin(p * 18) * exp(-p * 4) * 18 * factor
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
