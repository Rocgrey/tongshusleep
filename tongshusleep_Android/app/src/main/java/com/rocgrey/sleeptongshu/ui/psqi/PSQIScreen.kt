package com.rocgrey.sleeptongshu.ui.psqi

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

/** 与 iOS PSQI.swift / PSQIView.swift 同口径：18 题、7 成分各 0-3 分、总分 21。 */
private enum class InputKind { CLOCK, MINUTES, HOURS, FREQUENCY, QUALITY, ENERGY }

private data class PSQIQuestion(
    val id: String,
    val title: String,
    val text: String,
    val input: InputKind,
) {
    val options: List<String>
        get() = when (input) {
            InputKind.FREQUENCY -> listOf("没有", "每周不到 1 次", "每周 1–2 次", "每周 3 次或更多")
            InputKind.QUALITY -> listOf("非常好", "尚好", "较差", "很差")
            InputKind.ENERGY -> listOf("没有困难", "略有困难", "较困难", "很困难")
            else -> emptyList()
        }
}

private val componentNames = listOf("主观质量", "入睡耗时", "睡眠时长", "睡眠效率", "睡眠干扰", "助眠药物", "白天状态")

private val questions: List<PSQIQuestion> = buildList {
    add(PSQIQuestion("q1", "上床时间", "近 1 个月，通常几点上床准备睡觉？", InputKind.CLOCK))
    add(PSQIQuestion("q2", "入睡耗时", "从上床到实际睡着，通常需要多少分钟？", InputKind.MINUTES))
    add(PSQIQuestion("q3", "起床时间", "近 1 个月，通常几点起床？", InputKind.CLOCK))
    add(PSQIQuestion("q4", "实际睡眠", "每晚实际睡着多少小时？不包括躺着没睡着的时间。", InputKind.HOURS))
    val reasons = listOf(
        "a" to "无法在 30 分钟内入睡", "b" to "半夜或凌晨醒来", "c" to "起床上厕所",
        "d" to "呼吸不畅", "e" to "咳嗽或大声打鼾", "f" to "感觉太冷", "g" to "感觉太热",
        "h" to "做噩梦", "i" to "疼痛不适", "j" to "其他原因",
    )
    reasons.forEach { (key, reason) ->
        add(PSQIQuestion("q5$key", "睡眠干扰", "近 1 个月，因为「$reason」而睡不好，有多频繁？", InputKind.FREQUENCY))
    }
    add(PSQIQuestion("q6", "整体感受", "近 1 个月，你觉得自己的整体睡眠质量怎么样？", InputKind.QUALITY))
    add(PSQIQuestion("q7", "助眠药物", "使用药物帮助入睡的频率是多少？不要因为自测结果自行增减药物。", InputKind.FREQUENCY))
    add(PSQIQuestion("q8", "白天困倦", "开车、用餐、社交或日常活动时，因困倦难以保持清醒有多频繁？", InputKind.FREQUENCY))
    add(PSQIQuestion("q9", "精力状态", "保持足够精力完成事情，有多大困难？", InputKind.ENERGY))
}

private fun combined(sum: Int): Int = when {
    sum == 0 -> 0
    sum <= 2 -> 1
    sum <= 4 -> 2
    else -> 3
}

private data class PSQIResultData(
    val components: List<Int>,
    val efficiency: Double,
    val hours: Double,
    val concerns: List<String>,
) {
    val total: Int get() = components.sum()
    val quality: String get() = if (total <= 5) "整体睡眠质量较好" else "有些睡眠困扰值得关注"
    val direction: String
        get() = if (concerns.size > 1) "多个方面共同影响" else concerns.firstOrNull() ?: "未提示突出的困扰方向"
}

private val concernTitles = mapOf(
    "onset" to "入睡困难倾向",
    "waking" to "夜间易醒倾向",
    "short" to "睡眠时间偏短",
)
private val concernSuggestions = mapOf(
    "onset" to "固定起床时间；睡前留出安静的放松时间。长时间清醒时，可以离开床做些安静的事，困了再回床。",
    "waking" to "观察咖啡因、酒精、卧室噪声和温度的影响。醒后尽量不看时间、不刷手机，记录容易醒来的情境。",
    "short" to "为睡眠留出充足时间，观察是否因作息、工作或过早醒来而睡得少；不要自行大幅压缩卧床时间。",
)

/** 严格照搬 iOS PSQI.score 的七成分算法。 */
private fun score(answers: Map<String, Double>): Result<PSQIResultData> = runCatching {
    require(questions.all { answers[it.id] != null && answers[it.id]!!.isFinite() }) { "请完成全部 18 项，再查看结果。" }
    for (q in questions) {
        val v = answers[q.id]!!
        val valid = when (q.input) {
            InputKind.CLOCK -> v >= 0.0 && v < 1440.0 && v == v.toLong().toDouble()
            InputKind.MINUTES -> v in 0.0..1440.0
            InputKind.HOURS -> v in 0.0..24.0
            else -> v in 0.0..3.0 && v == v.toLong().toDouble()
        }
        require(valid) { "请检查「${q.title}」的填写内容。" }
    }
    val bed = ((answers["q3"]!!.toInt() - answers["q1"]!!.toInt() + 1440) % 1440)
    val hours = answers["q4"]!!
    require(bed > 0 && hours * 60 <= bed + 0.01) {
        "实际睡眠不能长于卧床时间。请核对上床、起床时间和实际睡眠时长；上床和起床不能相同。"
    }
    val latency = answers["q2"]!!
    val latencyPoints = when {
        latency <= 15 -> 0
        latency <= 30 -> 1
        latency <= 60 -> 2
        else -> 3
    }
    val efficiency = hours * 60 / bed.toDouble() * 100
    val disturbances = listOf("b", "c", "d", "e", "f", "g", "h", "i", "j").sumOf { answers["q5$it"]!!.toInt() }
    val components = listOf(
        answers["q6"]!!.toInt(),
        combined(latencyPoints + answers["q5a"]!!.toInt()),
        when {
            hours > 7 -> 0
            hours >= 6 -> 1
            hours >= 5 -> 2
            else -> 3
        },
        when {
            efficiency >= 85 -> 0
            efficiency >= 75 -> 1
            efficiency >= 65 -> 2
            else -> 3
        },
        when {
            disturbances == 0 -> 0
            disturbances <= 9 -> 1
            disturbances <= 18 -> 2
            else -> 3
        },
        answers["q7"]!!.toInt(),
        combined((answers["q8"]!! + answers["q9"]!!).toInt()),
    )
    val concerns = mutableListOf<String>()
    if (latency > 30 || answers["q5a"]!! >= 2) concerns.add("onset")
    if (answers["q5b"]!! >= 2) concerns.add("waking")
    if (hours < 6) concerns.add("short")
    PSQIResultData(components, efficiency, hours, concerns)
}

@Serializable
private data class PSQIEntryData(
    val id: String,
    val dateMs: Long,
    val total: Int,
    val quality: String,
    val answers: Map<String, Double>,
)

private class PSQIHistory(private val file: File) {
    private val json = Json { ignoreUnknownKeys = true }
    fun load(): List<PSQIEntryData> = runCatching {
        if (!file.exists()) return emptyList()
        json.decodeFromString<List<PSQIEntryData>>(file.readText()).sortedByDescending { it.dateMs }
    }.getOrDefault(emptyList())

    fun save(answers: Map<String, Double>, result: PSQIResultData): PSQIEntryData {
        val entry = PSQIEntryData(
            id = UUID.randomUUID().toString(),
            dateMs = System.currentTimeMillis(),
            total = result.total,
            quality = result.quality,
            answers = answers,
        )
        val next = (listOf(entry) + load()).take(24)
        file.parentFile?.mkdirs()
        file.writeText(json.encodeToString(next))
        return entry
    }

    fun delete(id: String) {
        file.writeText(json.encodeToString(load().filter { it.id != id }))
    }
}

private fun historyFile(context: android.content.Context, scope: String): File {
    val digest = MessageDigest.getInstance("SHA-256")
        .digest("psqi|$scope".toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }
    return File(context.filesDir, "PSQIHistory/$digest.json")
}

private fun formatClock(minuteOfDay: Double): String {
    val total = minuteOfDay.toInt().coerceIn(0, 1439)
    return "%02d:%02d".format(total / 60, total % 60)
}

@Composable
fun PSQIScreen() {
    val palette = LocalSleepPalette.current
    val container = LocalAppContainer.current
    val context = LocalContext.current
    val scope = container.accountStore.userScope()
    val history = remember(scope) { PSQIHistory(historyFile(context, scope)) }

    var entries by remember(scope) { mutableStateOf(history.load()) }
    var step by remember { mutableIntStateOf(0) } // 0=首页, 1..18=答题, 19=结果
    val answers = remember { mutableStateMapOf<String, Double>() }
    var error by remember { mutableStateOf<String?>(null) }
    var result by remember { mutableStateOf<PSQIResultData?>(null) }
    var viewing by remember { mutableStateOf<PSQIEntryData?>(null) }

    when {
        viewing != null -> {
            val entry = viewing!!
            val res = score(entry.answers).getOrNull()
            PSQIResultView(entry, res, palette) { viewing = null }
        }
        step == 0 -> {
            Column(
                modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Text("认识我的睡眠", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Semibold, color = palette.ink)
                Text("PSQI · 18项", style = MaterialTheme.typography.labelMedium, color = palette.muted)
                Text("回顾近一个月", style = MaterialTheme.typography.titleMedium, color = palette.ink)
                Button(
                    onClick = { answers.clear(); error = null; step = 1 },
                    modifier = Modifier.fillMaxWidth(),
                ) { Text("开始自测") }
                Text("仅作科普参考，不作诊断", style = MaterialTheme.typography.labelSmall, color = palette.muted)
                Text("自测记录", style = MaterialTheme.typography.titleMedium, color = palette.ink)
                if (entries.isEmpty()) {
                    Text("完成后，这里会留下你的自测记录。", style = MaterialTheme.typography.bodyMedium, color = palette.muted)
                } else {
                    entries.forEach { entry ->
                        Card(
                            modifier = Modifier.fillMaxWidth().clickable { viewing = entry },
                            colors = CardDefaults.cardColors(containerColor = palette.surface),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth().padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.CHINESE).format(Date(entry.dateMs)),
                                        style = MaterialTheme.typography.bodyMedium, color = palette.ink,
                                    )
                                    Text(entry.quality, style = MaterialTheme.typography.labelSmall, color = palette.muted)
                                }
                                Text("${entry.total} / 21", style = MaterialTheme.typography.titleMedium, color = palette.teal)
                                TextButton(onClick = { history.delete(entry.id); entries = history.load() }) { Text("删除") }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                Text(
                    "7 个方面各 0–3 分：主观质量、入睡耗时、睡眠时长、睡眠效率、睡眠干扰、助眠药物、白天状态。睡眠效率 = 实际睡眠 ÷ 卧床时间 × 100%。本问卷按习惯钟点计算卧床时间，适用于通常的一次主睡眠。",
                    style = MaterialTheme.typography.labelSmall, color = palette.muted,
                )
                Text(
                    "参考：匹兹堡睡眠质量指数（The Pittsburgh Sleep Quality Index），Buysse DJ 等，1989。",
                    style = MaterialTheme.typography.labelSmall, color = palette.muted,
                )
            }
        }
        step in 1..questions.size -> {
            val q = questions[step - 1]
            var text by remember(step) {
                mutableStateOf(answers[q.id]?.let { v ->
                    when (q.input) {
                        InputKind.CLOCK -> formatClock(v)
                        else -> if (v == v.toLong().toDouble()) v.toLong().toString() else v.toString()
                    }
                } ?: "")
            }
            Column(
                modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text("${step} / ${questions.size} · ${q.title}", style = MaterialTheme.typography.titleSmall, color = palette.teal)
                Text(q.text, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Semibold, color = palette.ink)
                Text("请根据近 1 个月的通常情况回答。", style = MaterialTheme.typography.labelSmall, color = palette.muted)

                when (q.input) {
                    InputKind.CLOCK, InputKind.MINUTES, InputKind.HOURS -> {
                        OutlinedTextField(
                            value = text,
                            onValueChange = { text = it },
                            label = {
                                Text(when (q.input) {
                                    InputKind.CLOCK -> "时间，如 23:30"
                                    InputKind.MINUTES -> "分钟"
                                    else -> "小时，可填小数"
                                })
                            },
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                        )
                    }
                    else -> {
                        q.options.forEachIndexed { idx, title ->
                            val selected = answers[q.id] == idx.toDouble()
                            Card(
                                modifier = Modifier.fillMaxWidth().clickable { answers[q.id] = idx.toDouble() },
                                colors = CardDefaults.cardColors(
                                    containerColor = if (selected) palette.teal.copy(alpha = 0.16f) else palette.surface,
                                ),
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(16.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) { Text(title, color = palette.ink) }
                            }
                        }
                    }
                }
                error?.let { Text(it, color = palette.rose, style = MaterialTheme.typography.bodySmall) }
                Text("仅作科普参考，不作诊断", style = MaterialTheme.typography.labelSmall, color = palette.muted)
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(onClick = { if (step > 1) step--; error = null }, modifier = Modifier.weight(1f)) { Text("上一题") }
                    Button(
                        onClick = {
                            if (q.input == InputKind.CLOCK || q.input == InputKind.MINUTES || q.input == InputKind.HOURS) {
                                val v = parseInput(q.input, text)
                                if (v == null) {
                                    error = "请正确填写「${q.title}」"
                                    return@Button
                                }
                                answers[q.id] = v
                            }
                            if (!answers.containsKey(q.id)) {
                                error = "请选择一项"
                                return@Button
                            }
                            error = null
                            if (step == questions.size) {
                                val scored = score(answers)
                                scored.onSuccess {
                                    result = it
                                    history.save(answers, it)
                                    entries = history.load()
                                    step = questions.size + 1
                                }.onFailure { error = it.message ?: "评分失败" }
                            } else step++
                        },
                        modifier = Modifier.weight(1f),
                    ) { Text(if (step == questions.size) "查看结果" else "下一题") }
                }
            }
        }
        else -> {
            val res = result
            if (res != null) {
                PSQIResultView(
                    PSQIEntryData("", System.currentTimeMillis(), res.total, res.quality, answers.toMap()),
                    res,
                    palette,
                ) { step = 0 }
            }
        }
    }
}

private fun parseInput(kind: InputKind, raw: String): Double? = runCatching {
    val s = raw.trim()
    if (kind == InputKind.CLOCK) {
        val parts = s.split(":")
        require(parts.size == 2)
        val h = parts[0].toInt()
        val m = parts[1].toInt()
        require(h in 0..23 && m in 0..59)
        (h * 60 + m).toDouble()
    } else s.toDouble()
}.getOrNull()

@Composable
private fun PSQIResultView(
    entry: PSQIEntryData,
    res: PSQIResultData?,
    palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette,
    onClose: () -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (res == null) {
            Text("历史记录暂不可读", color = palette.rose)
            Button(onClick = onClose) { Text("返回") }
            return@Column
        }
        Text("${entry.total} / 21", style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Bold, color = palette.teal)
        Text("PSQI 自测分数", style = MaterialTheme.typography.labelMedium, color = palette.muted)
        Text(res.quality, style = MaterialTheme.typography.titleMedium, color = palette.ink)
        Text("仅作科普参考，不作诊断", style = MaterialTheme.typography.labelSmall, color = palette.muted)
        Text("七个方面，各 0–3 分", style = MaterialTheme.typography.titleMedium, color = palette.ink)
        componentNames.forEachIndexed { idx, name ->
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(name, modifier = Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = palette.ink)
                Text("${res.components.getOrElse(idx) { 0 }} / 3", color = palette.teal)
            }
            Spacer(Modifier.height(4.dp))
        }
        Text("你更值得照顾的方向", style = MaterialTheme.typography.titleMedium, color = palette.ink)
        Text(res.direction, style = MaterialTheme.typography.titleSmall, color = palette.rose)
        res.concerns.forEach { key ->
            Column(
                modifier = Modifier.fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(palette.surface)
                    .padding(14.dp),
            ) {
                Text(concernTitles[key] ?: key, fontWeight = FontWeight.Semibold, color = palette.ink)
                Text(concernSuggestions[key] ?: "", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
        }
        if (res.concerns.isEmpty()) {
            Text("继续保持规律作息", style = MaterialTheme.typography.bodyMedium, color = palette.muted)
        }
        Button(onClick = onClose, modifier = Modifier.fillMaxWidth()) { Text("完成") }
    }
}
