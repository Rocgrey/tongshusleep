package com.rocgrey.sleeptongshu.ui.classroom

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Air
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Nightlight
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.LocalRootNav
import com.rocgrey.sleeptongshu.core.api.ApiClient
import com.rocgrey.sleeptongshu.core.api.ClassroomItem
import com.rocgrey.sleeptongshu.core.data.AppPreferences
import com.rocgrey.sleeptongshu.core.reminders.ReminderScheduler
import com.rocgrey.sleeptongshu.ui.theme.AppAppearance
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.time.LocalDate
import java.util.Locale

/** 睡眠学堂首页：对齐 iOS SleepClassroomView 的课程/阅读分段与手风琴课程排版。 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SleepClassroomScreen() {
    val container = LocalAppContainer.current
    val context = LocalContext.current
    val nav = LocalRootNav.current
    val palette = LocalSleepPalette.current
    val scope = rememberCoroutineScope()

    var items by remember { mutableStateOf(container.contentStore.all()) }
    var catalogInitialized by remember { mutableStateOf(container.contentStore.isCatalogInitialized()) }
    var refreshing by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var section by remember { mutableStateOf("课程") }
    val expandedCourses = remember { mutableStateMapOf<String, Boolean>() }

    fun refresh(force: Boolean) {
        scope.launch {
            refreshing = true
            try {
                container.contentStore.refresh(force = force, userScope = container.accountStore.userScope())
                items = container.contentStore.all()
                catalogInitialized = container.contentStore.isCatalogInitialized()
            } finally {
                refreshing = false
            }
        }
    }

    LaunchedEffect(Unit) { refresh(force = false) }

    val prefs = container.preferences
    val appearance by prefs.appearance.collectAsStateWithLifecycle(initialValue = AppAppearance.FRESH)
    val dailyReminder by prefs.dailyReminder.collectAsStateWithLifecycle(initialValue = false)
    val bedtimeReminder by prefs.bedtimeReminder.collectAsStateWithLifecycle(initialValue = false)
    val dailyMinute by prefs.dailyMinute.collectAsStateWithLifecycle(initialValue = 1200)
    val bedtimeMinute by prefs.bedtimeMinute.collectAsStateWithLifecycle(initialValue = 1320)
    val remoteReminders by prefs.remoteReminders.collectAsStateWithLifecycle(initialValue = false)
    val saveCandidateVoice by prefs.saveCandidateVoice.collectAsStateWithLifecycle(initialValue = false)

    Box(modifier = Modifier.fillMaxSize().background(palette.background)) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            // 标题栏：睡眠学堂 + 刷新 + 设置（对齐 iOS）
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "睡眠学堂",
                        style = MaterialTheme.typography.titleLarge,
                        color = palette.ink,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(onClick = { refresh(force = true) }, enabled = !refreshing) {
                        Icon(Icons.Filled.Refresh, contentDescription = "刷新课堂内容", tint = palette.muted)
                    }
                    IconButton(onClick = { showSettings = true }) {
                        Icon(Icons.Filled.Settings, contentDescription = "设置", tint = palette.muted)
                    }
                }
            }

            // 分段选择器：课程 / 阅读（对齐 iOS segmented picker）
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(palette.surface)
                        .padding(4.dp),
                ) {
                    listOf("课程", "阅读").forEach { tab ->
                        val selected = section == tab
                        Text(
                            text = tab,
                            color = if (selected) palette.ink else palette.muted,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            style = MaterialTheme.typography.bodyMedium,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(9.dp))
                                .background(if (selected) palette.background else Color.Transparent)
                                .clickable { section = tab }
                                .padding(vertical = 10.dp),
                        )
                    }
                }
            }

            if (!catalogInitialized) {
                item {
                    Text(
                        text = "内容服务暂不可用，当前显示本机保存内容",
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.muted,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(palette.surface).padding(12.dp),
                    )
                }
            }
            if (refreshing) {
                item { Text("正在更新课堂…", style = MaterialTheme.typography.bodySmall, color = palette.muted) }
            }

            // 课程栏：与 iOS 一致的手风琴卡片
            if (section == "课程") {
                val courses = container.contentStore.courses()
                if (courses.isEmpty()) {
                    item {
                        Text(
                            "课程正在准备中",
                            style = MaterialTheme.typography.bodyMedium,
                            color = palette.muted,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(palette.surface).padding(24.dp),
                        )
                    }
                } else {
                    courses.forEach { course ->
                        val lessons = container.contentStore.chaptersOf(course.id)
                        val expanded = expandedCourses[course.id] == true
                        item {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                // 课程封面(2.2:1) + 标题 + 展开箭头 + N节课程
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(palette.surface)
                                        .clickable {
                                            if (lessons.isEmpty()) {
                                                val playable = course.mediaUrl
                                                if (playable != null && playable.startsWith("https://")) {
                                                    nav.navigate("classroom/video/${course.id}")
                                                } else {
                                                    nav.navigate("classroom/article/${course.id}")
                                                }
                                            } else {
                                                expandedCourses[course.id] = !expanded
                                            }
                                        }
                                        .padding(10.dp),
                                ) {
                                    RemoteCover(
                                        url = resolveCover(course),
                                        title = course.title,
                                        ratio = 2.2f,
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                    Spacer(Modifier.height(10.dp))
                                    Row(verticalAlignment = Alignment.Top) {
                                        Text(
                                            text = readerTitle(course),
                                            style = MaterialTheme.typography.titleMedium,
                                            color = palette.ink,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier.weight(1f),
                                        )
                                        Icon(
                                            imageVector = when {
                                                lessons.isEmpty() -> Icons.Filled.PlayArrow
                                                expanded -> Icons.Filled.ExpandLess
                                                else -> Icons.Filled.ExpandMore
                                            },
                                            contentDescription = null,
                                            tint = palette.teal,
                                            modifier = Modifier.size(24.dp),
                                        )
                                    }
                                    if (lessons.isNotEmpty()) {
                                        Text(
                                            text = "${lessons.size} 节课程",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = palette.muted,
                                        )
                                    }
                                }
                                // 展开后的章节行（16:9 缩略图 + 播放图标 + 标题 + 时长）
                                if (expanded) {
                                    lessons.forEach { lesson ->
                                        CourseLessonRow(
                                            item = lesson,
                                            fallbackCover = resolveCover(course),
                                            playable = lesson.mediaUrl?.startsWith("https://") == true,
                                            onClick = {
                                                if (lesson.mediaUrl?.startsWith("https://") == true) {
                                                    nav.navigate("classroom/video/${lesson.id}")
                                                } else {
                                                    nav.navigate("classroom/article/${lesson.id}")
                                                }
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                // 阅读栏：与 iOS ContentTile 一致的卡片排版
                val articleList = buildList {
                    container.contentStore.dailyArticle(LocalDate.now())?.let { add(it) }
                    container.contentStore.articles().forEach { article ->
                        if (none { it.id == article.id }) add(article)
                    }
                }.distinctBy { it.id }
                if (articleList.isEmpty()) {
                    item {
                        Text(
                            "暂无已发布文章",
                            style = MaterialTheme.typography.bodyMedium,
                            color = palette.muted,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(palette.surface).padding(24.dp),
                        )
                    }
                } else {
                    articleList.forEachIndexed { index, article ->
                        val isDaily = index == 0 && article.id == container.contentStore.dailyArticle(LocalDate.now())?.id
                        item {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(palette.surface)
                                    .clickable { nav.navigate("classroom/article/${article.id}") }
                                    .padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                RemoteCover(
                                    url = article.cover,
                                    title = article.title,
                                    ratio = 1.6f,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                                if (isDaily) {
                                    Text(
                                        "今日阅读",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = palette.background,
                                        modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(palette.teal).padding(horizontal = 8.dp, vertical = 3.dp),
                                    )
                                }
                                Text(article.title, style = MaterialTheme.typography.titleSmall, color = palette.ink, fontWeight = FontWeight.SemiBold)
                                article.summary?.let {
                                    Text(it, style = MaterialTheme.typography.bodySmall, color = palette.muted, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                }
                                article.category?.let {
                                    Text(it, style = MaterialTheme.typography.labelSmall, color = palette.teal)
                                }
                            }
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }

        if (showSettings) {
            ModalBottomSheet(onDismissRequest = { showSettings = false }) {
                ClassroomSettingsPanel(
                    appearance = appearance,
                    dailyReminder = dailyReminder,
                    bedtimeReminder = bedtimeReminder,
                    dailyMinute = dailyMinute,
                    bedtimeMinute = bedtimeMinute,
                    remoteReminders = remoteReminders,
                    saveCandidateVoice = saveCandidateVoice,
                    onAppearance = { scope.launch { container.preferences.setAppearance(it) } },
                    onRemindersChange = { daily, bedtime, dailyMin, bedtimeMin, remote ->
                        scope.launch {
                            container.preferences.setReminders(daily, bedtime, dailyMin, bedtimeMin, remote)
                            ReminderScheduler.reschedule(context)
                        }
                    },
                    onSaveCandidateVoice = { scope.launch { container.preferences.setSaveCandidateVoice(it) } },
                )
            }
        }
    }
}

/** 与 iOS readerTitle 对齐的展示标题。 */
private fun readerTitle(item: ClassroomItem): String = when (item.id) {
    "insomnia-course" -> "失眠诊疗指南学习"
    "cbti" -> "改善睡眠方法"
    "sleep-harm" -> "失眠的危害"
    "course-l1" -> "为什么会失眠？"
    "course-l2" -> "睡不好，会带来哪些影响？"
    else -> item.title
}

/** 与 iOS resolvedCover 对齐：网络封面直接用，占位符按章节匹配官网图。 */
private fun resolveCover(item: ClassroomItem): String? {
    val supplied = item.cover?.trim().orEmpty()
    if (supplied.startsWith("http://") || supplied.startsWith("https://")) return supplied
    if (supplied.isEmpty() || supplied == "course-cover") {
        val chapter = Regex("/video/course-l([1-5])\\.mp4").find(item.mediaUrl.orEmpty())?.groupValues?.get(1)
        if (chapter != null) return "https://sleep.tongshugene.net/assets/video/course-l$chapter.jpg"
    }
    return null
}

/** 章节行：对齐 iOS CourseLessonRow（16:9 缩略图 112dp + 播放图标 + 标题 + 时长 + 右箭头）。 */
@Composable
private fun CourseLessonRow(
    item: ClassroomItem,
    fallbackCover: String?,
    playable: Boolean,
    onClick: () -> Unit,
) {
    val palette = LocalSleepPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(palette.surface)
            .clickable(onClick = onClick)
            .padding(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .width(100.dp)
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(8.dp)),
        ) {
            RemoteCover(url = item.cover ?: fallbackCover, title = item.title, ratio = 16f / 9f, modifier = Modifier.fillMaxSize())
            Icon(
                Icons.Filled.PlayArrow,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.align(Alignment.Center).size(28.dp),
            )
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text((if (item.requiresMembership()) "会员 · " else "免费 · ") + item.title, style = MaterialTheme.typography.bodyMedium, color = palette.ink, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(
                text = when {
                    !playable -> "视频正在准备"
                    item.duration != null && item.duration > 0 -> "约 ${(item.duration / 60).toInt().coerceAtLeast(1)} 分钟 · 点击播放"
                    else -> "点击播放"
                },
                style = MaterialTheme.typography.bodySmall,
                color = palette.muted,
            )
        }
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = palette.teal, modifier = Modifier.size(18.dp))
    }
}

/** 网络封面加载：成功显示图片，失败降级渐变首字占位（无额外依赖）。 */
@Composable
private fun RemoteCover(
    url: String?,
    title: String,
    ratio: Float,
    modifier: Modifier = Modifier,
) {
    var bitmap by remember(url) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(url) {
        val u = url ?: return@LaunchedEffect
        if (!u.startsWith("https://") && !u.startsWith("http://")) return@LaunchedEffect
        bitmap = withContext(Dispatchers.IO) {
            try {
                val req = Request.Builder().url(u).build()
                OkHttpClient().newCall(req).execute().use { resp ->
                    if (resp.isSuccessful) {
                        val bytes = resp.body?.bytes() ?: return@use null
                        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    } else null
                }
            } catch (_: Exception) {
                null
            }
        }
    }
    val bmp = bitmap
    if (bmp != null) {
        Image(
            bitmap = bmp.asImageBitmap(),
            contentDescription = title,
            contentScale = ContentScale.Crop,
            modifier = modifier.aspectRatio(ratio).clip(RoundedCornerShape(8.dp)),
        )
    } else {
        CoverPlaceholder(
            title = title,
            modifier = modifier.aspectRatio(ratio),
        )
    }
}

@Composable
private fun RelaxCard(icon: ImageVector, label: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val palette = LocalSleepPalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(palette.surface)
            .clickable(onClick = onClick)
            .padding(14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(icon, contentDescription = null, tint = palette.teal, modifier = Modifier.size(28.dp))
        Text(label, style = MaterialTheme.typography.titleSmall, color = palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

private fun openExternal(context: android.content.Context, url: String?) {
    if (url.isNullOrBlank()) return
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    } catch (_: Exception) {
    }
}

/** 课堂设置面板：外观 / 提醒 / 远程推送 / 候选语音。 */
@Composable
private fun ClassroomSettingsPanel(
    appearance: AppAppearance,
    dailyReminder: Boolean,
    bedtimeReminder: Boolean,
    dailyMinute: Int,
    bedtimeMinute: Int,
    remoteReminders: Boolean,
    saveCandidateVoice: Boolean,
    onAppearance: (AppAppearance) -> Unit,
    onRemindersChange: (daily: Boolean, bedtime: Boolean, dailyMin: Int, bedtimeMin: Int, remote: Boolean) -> Unit,
    onSaveCandidateVoice: (Boolean) -> Unit,
) {
    val palette = LocalSleepPalette.current
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("设置", style = MaterialTheme.typography.titleMedium, color = palette.ink)
        Text("外观", style = MaterialTheme.typography.titleSmall, color = palette.ink)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AppAppearance.entries.forEach { option ->
                FilterChip(
                    selected = appearance == option,
                    onClick = { onAppearance(option) },
                    label = { Text(option.label) },
                )
            }
        }
        ReminderRows(
            daily = dailyReminder,
            bedtime = bedtimeReminder,
            dailyMinute = dailyMinute,
            bedtimeMinute = bedtimeMinute,
            remote = remoteReminders,
            onChange = onRemindersChange,
        )
        Text(
            text = "远程推送需要服务器下发通知；本端未集成 FCM 前仅会同步提醒偏好到服务器。",
            style = MaterialTheme.typography.bodySmall,
            color = palette.muted,
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("保存候选语音", style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                Text("监测过程中保留原始候选语音片段", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            Switch(checked = saveCandidateVoice, onCheckedChange = { onSaveCandidateVoice(it) })
        }
    }
}

/** 提醒开关与时间行（课堂设置与账号页共用逻辑的课堂侧实现）。 */
@Composable
internal fun ReminderRows(
    daily: Boolean,
    bedtime: Boolean,
    dailyMinute: Int,
    bedtimeMinute: Int,
    remote: Boolean,
    onChange: (daily: Boolean, bedtime: Boolean, dailyMin: Int, bedtimeMin: Int, remote: Boolean) -> Unit,
) {
    val palette = LocalSleepPalette.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("每日阅读提醒", style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                Text("每天 ${formatMinuteOfDay(dailyMinute)} 提醒今日阅读", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            Switch(checked = daily, onCheckedChange = { onChange(it, bedtime, dailyMinute, bedtimeMinute, remote) })
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("时间", style = MaterialTheme.typography.bodyMedium, color = palette.muted, modifier = Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                FilterChip(
                    selected = false,
                    onClick = { val next = ((dailyMinute - 30 + 1440) % 1440); onChange(daily, bedtime, next, bedtimeMinute, remote) },
                    label = { Text("-30 分") },
                )
                Text(formatMinuteOfDay(dailyMinute), style = MaterialTheme.typography.titleSmall, color = palette.ink)
                FilterChip(
                    selected = false,
                    onClick = { val next = ((dailyMinute + 30) % 1440); onChange(daily, bedtime, next, bedtimeMinute, remote) },
                    label = { Text("+30 分") },
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("睡前提醒", style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                Text("每天 ${formatMinuteOfDay(bedtimeMinute)} 提醒准备休息", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            Switch(checked = bedtime, onCheckedChange = { onChange(daily, it, dailyMinute, bedtimeMinute, remote) })
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("时间", style = MaterialTheme.typography.bodyMedium, color = palette.muted, modifier = Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                FilterChip(
                    selected = false,
                    onClick = { val next = ((bedtimeMinute - 30 + 1440) % 1440); onChange(daily, bedtime, dailyMinute, next, remote) },
                    label = { Text("-30 分") },
                )
                Text(formatMinuteOfDay(bedtimeMinute), style = MaterialTheme.typography.titleSmall, color = palette.ink)
                FilterChip(
                    selected = false,
                    onClick = { val next = ((bedtimeMinute + 30) % 1440); onChange(daily, bedtime, dailyMinute, next, remote) },
                    label = { Text("+30 分") },
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("远程推送提醒", style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                Text("登录后同步提醒偏好到服务器", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            Switch(checked = remote, onCheckedChange = { onChange(daily, bedtime, dailyMinute, bedtimeMinute, it) })
        }
    }
}

/** 分钟数（0..1439）转 HH:mm 文案。 */
internal fun formatMinuteOfDay(minute: Int): String {
    val safe = minute.coerceIn(0, 1439)
    return String.format(Locale.US, "%02d:%02d", safe / 60, safe % 60)
}

/** 主题色渐变 + 首字占位封面（Android 无 iOS 资源图）。 */
@Composable
internal fun CoverPlaceholder(title: String, modifier: Modifier = Modifier, colors: List<Color>? = null) {
    val palette = LocalSleepPalette.current
    val gradient = colors ?: listOf(palette.teal, palette.mint)
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(Brush.linearGradient(gradient)),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = title.take(1).ifBlank { "课" },
            style = MaterialTheme.typography.titleLarge,
            color = Color.White,
            fontWeight = FontWeight.SemiBold,
        )
    }
}
