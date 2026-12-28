package com.rocgrey.sleeptongshu.ui.monitoring

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.core.ble.EncryptedBandChannel
import com.rocgrey.sleeptongshu.core.ble.GattVitalsClient
import com.rocgrey.sleeptongshu.core.ble.IwownSdkManager
import com.rocgrey.sleeptongshu.core.ble.StBandChannel
import com.rocgrey.sleeptongshu.core.ble.VeepooChannel
import com.rocgrey.sleeptongshu.core.monitor.PhoneMonitorResultBus
import com.rocgrey.sleeptongshu.core.monitor.PhoneMonitorService
import com.rocgrey.sleeptongshu.core.sleep.SleepBackup
import com.rocgrey.sleeptongshu.core.sleep.SleepRecordMapper
import com.rocgrey.sleeptongshu.core.sleep.SleepSource
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import java.io.File
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 监测页（对应 iOS MonitoringView）：手机监测 + BLE 设备 + 厂商通道 + 本地数据。 */
@Composable
fun MonitoringScreen() {
    val container = LocalAppContainer.current
    val context = LocalContext.current
    val palette = LocalSleepPalette.current
    val scope = rememberCoroutineScope()
    val prefs = container.preferences
    val db = container.database

    // ---------- 手机监测 ----------
    val running by PhoneMonitorService.running.collectAsStateWithLifecycle()
    val minutes by PhoneMonitorService.minuteCount.collectAsStateWithLifecycle()
    val phoneNight by PhoneMonitorResultBus.latest.collectAsStateWithLifecycle()
    val saveVoice by prefs.saveCandidateVoice.collectAsStateWithLifecycle(initialValue = false)
    var message by remember { mutableStateOf<String?>(null) }
    var confirmDelete by remember { mutableStateOf<String?>(null) }

    val audioLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) {
            PhoneMonitorService.start(context)
        } else {
            message = "需要麦克风权限才能进行手机监测"
        }
    }

    // ---------- BLE 设备 ----------
    var vitals by remember { mutableStateOf(listOf<com.rocgrey.sleeptongshu.core.data.WearableVitalEntity>()) }
    val bleClient = remember {
        GattVitalsClient(context) { entity ->
            scope.launch {
                db.wearableVitalDao().insertAll(listOf(entity))
                vitals = db.wearableVitalDao().all()
            }
        }
    }
    val gattStatus by bleClient.status.collectAsStateWithLifecycle()
    val scanned by bleClient.devices.collectAsStateWithLifecycle()
    val scanning by bleClient.scanning.collectAsStateWithLifecycle()

    val bleLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { result ->
        if (blePermissions().all { result[it] == true }) bleClient.startScan()
        else message = "请允许蓝牙扫描与连接权限后重试"
    }

    // ---------- BIO-7349（Iwown SDK） ----------
    val iwownState by IwownSdkManager.connectionState.collectAsStateWithLifecycle()
    val iwownDevice by IwownSdkManager.deviceInfo.collectAsStateWithLifecycle()
    val iwownScans by IwownSdkManager.scanResults.collectAsStateWithLifecycle()
    val iwownEvent by IwownSdkManager.lastEvent.collectAsStateWithLifecycle()
    var iwownCapturing by remember { mutableStateOf(false) }
    var iwownHeartMeasuring by remember { mutableStateOf(false) }

    val iwownScanLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { result ->
        if (blePermissions().all { result[it] == true }) IwownSdkManager.startScan()
        else message = "请允许蓝牙扫描与连接权限后重试"
    }

    // 采集原始信号 20 秒后自动停止
    LaunchedEffect(iwownCapturing) {
        if (iwownCapturing) {
            delay(20_000)
            IwownSdkManager.stopSensorCapture()
            iwownCapturing = false
        }
    }

    // ---------- 备份导入 ----------
    val importLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val text = context.contentResolver.openInputStream(uri)
                    ?.use { it.readBytes().toString(Charsets.UTF_8) }
                    ?: error("无法读取所选文件")
                val existing = db.sleepRecordDao().all().map { it.id }.toSet()
                val imported = SleepBackup.import(text, existing)
                imported.forEach { db.sleepRecordDao().upsert(SleepRecordMapper.toEntity(it)) }
                message = "导入完成：新增 ${imported.size} 条记录"
            } catch (e: Exception) {
                message = "导入失败：${e.message}"
            }
        }
    }

    var mode by remember { mutableStateOf(if (running || phoneNight != null) 1 else 0) }
    var pending by remember { mutableStateOf<com.rocgrey.sleeptongshu.core.ble.RememberedDevice?>(null) }
    var focus by remember { mutableStateOf<String?>(null) }
    val storage = remember { context.getSharedPreferences("known_wearables", 0) }
    var known by remember { mutableStateOf(storage.all.keys.sorted()) }
    LaunchedEffect(gattStatus.connected, focus) {
        val id = focus
        if (gattStatus.connected && id != null && scanned.any { it.address == id }) {
            storage.edit().putString(id, scanned.first { it.address == id }.name).apply()
            known = storage.all.keys.sorted()
        }
    }
    androidx.compose.runtime.DisposableEffect(bleClient) {
        onDispose { bleClient.stopScan(); bleClient.disconnect() }
    }
    pending?.let { device ->
        androidx.compose.material3.AlertDialog(onDismissRequest = { pending = null },
            title = { Text("连接 ${device.name}？") },
            text = { Text("请确认设备尾号 ${device.address.takeLast(5)}。此入口读取标准蓝牙服务，不代表支持厂商历史同步。") },
            confirmButton = { TextButton(onClick = {
                pending = null
                if (blePermissions().all { context.checkSelfPermission(it) == android.content.pm.PackageManager.PERMISSION_GRANTED }) {
                    bleClient.stopScan(); bleClient.disconnect(); focus = device.address; bleClient.connect(device.address)
                } else message = "请先点击扫描设备，授予蓝牙权限"
            }) { Text("确认连接") } },
            dismissButton = { TextButton(onClick = { pending = null }) { Text("取消") } })
    }

    // ---------- 睡眠目标 ----------
    val goalHours by prefs.sleepGoalHours.collectAsStateWithLifecycle(initialValue = 8f)
    var goalText by remember(goalHours) { mutableStateOf(goalHours.toString()) }

    LaunchedEffect(Unit) {
        vitals = db.wearableVitalDao().all()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        com.rocgrey.sleeptongshu.ui.sleep.TongshuSegmented(
            listOf("设备监测", "手机监测", "本地数据"), mode, { next ->
                if (next != 0 && scanning) bleClient.stopScan()
                if (next != 0 && iwownState == "scan") IwownSdkManager.stopScan()
                mode = next
            })
        if (running && mode != 1) TextButton(onClick = { mode = 1 }) { Text("手机监测中 · 返回查看") }
        if (mode == 1) {

        // ---------- 手机监测面板 ----------
        Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("晚安，放松下来", style = MaterialTheme.typography.titleMedium)
                Text(
                    "用手机麦克风与加速度计记录夜间环境声音与体动，停止后按静默窗启发式估算入睡时长。" +
                        if (PhoneMonitorService.CLASSIFIER_AVAILABLE) "" else "（本版本无声音分类：鼾声/说话时长不统计）",
                    style = MaterialTheme.typography.bodySmall,
                    color = palette.muted,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(
                        onClick = {
                            val granted = ContextCompat.checkSelfPermission(
                                context,
                                Manifest.permission.RECORD_AUDIO,
                            ) == PackageManager.PERMISSION_GRANTED
                            if (granted) {
                                PhoneMonitorService.start(context)
                            } else {
                                audioLauncher.launch(Manifest.permission.RECORD_AUDIO)
                            }
                        },
                        enabled = !running,
                    ) {
                        Text("开始监测")
                    }
                    Button(
                        onClick = { PhoneMonitorService.stop(context) },
                        enabled = running,
                    ) {
                        Text("停止监测")
                    }
                }
                if (running) {
                    Text(
                        "监测中：已聚合 $minutes 分钟",
                        style = MaterialTheme.typography.bodyMedium,
                        color = palette.mint,
                    )
                }
                phoneNight?.let { night ->
                    Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text("最近一夜（手机监测）", style = MaterialTheme.typography.titleSmall)
                            Text(
                                "估算入睡后时长：" + (night.estimatedMinutes?.let {
                                    "${it / 60}小时${it % 60}分"
                                } ?: "未检出明确入睡点"),
                            )
                            Text("音频采集：${night.audioSeconds ?: 0} 秒")
                            Text("体动样本：${night.movementSamples ?: 0} 次")
                            Text(
                                "鼾声/说话：未统计（无声音分类器）",
                                style = MaterialTheme.typography.bodySmall,
                                color = palette.muted,
                            )
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("保存候选语音", style = MaterialTheme.typography.titleSmall)
                        Text(
                            "仅保存偏好设置；本轮版本不做录音文件保存。",
                            style = MaterialTheme.typography.bodySmall,
                            color = palette.muted,
                        )
                    }
                    Switch(
                        checked = saveVoice,
                        onCheckedChange = { checked ->
                            scope.launch { prefs.setSaveCandidateVoice(checked) }
                        },
                    )
                }
            }
        }

        }
        if (mode == 0) {
        // ---------- BLE 设备面板 ----------
        Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("附近设备", style = MaterialTheme.typography.titleMedium)
                Text(
                    "仅展示设备实际提供的电量与体征。KB09、HK50、HK90 的专有历史同步暂未接入；BIO-7349 请用下方专用入口。",
                    style = MaterialTheme.typography.bodySmall,
                    color = palette.muted,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(onClick = { bleLauncher.launch(blePermissions()) }) {
                        Text(if (scanning) "扫描中…" else "扫描设备")
                    }
                    if (scanning) {
                        TextButton(onClick = { bleClient.stopScan() }) { Text("停止扫描") }
                    }
                }
                if (known.isNotEmpty()) Text("记住的设备", color = palette.teal)
                known.forEach { address ->
                    val name = storage.getString(address, null) ?: "设备"
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("$name · ${address.takeLast(5)}", Modifier.weight(1f))
                        if (focus == address && gattStatus.connected) {
                            TextButton(onClick = { bleClient.disconnect(); focus = null }) { Text("断开") }
                        } else TextButton(onClick = { pending = com.rocgrey.sleeptongshu.core.ble.RememberedDevice(address, name, address) }) { Text("重连") }
                        TextButton(onClick = {
                            if (focus == address) { bleClient.disconnect(); focus = null }
                            storage.edit().remove(address).apply(); known = known - address
                        }) { Text("忘记") }
                    }
                }
                if (scanned.isEmpty()) {
                    Text(
                        if (scanning) "正在搜索附近设备…" else "暂无扫描结果",
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.muted,
                    )
                }
                scanned.forEach { device ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(device.name, style = MaterialTheme.typography.bodyMedium)
                            Text(
                                "标准蓝牙 · ${device.address.takeLast(5)}",
                                style = MaterialTheme.typography.bodySmall,
                                color = palette.muted,
                            )
                        }
                        TextButton(onClick = { pending = device }) {
                            Text("连接")
                        }
                    }
                }
                Text(gattStatus.message, style = MaterialTheme.typography.bodySmall)
            }
        }

        // ---------- BIO-7349（Iwown SDK）面板 ----------
        Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("BIO-7349（Iwown SDK）", style = MaterialTheme.typography.titleMedium)
                Text(
                    "厂商 BLE SDK 通道：支持扫描连接、电量/固件信息、实时心率测量、" +
                        "原始信号采集（ACC/BIOZ/PPG）与最近 3 天历史同步（含 AI 睡眠计算）。",
                    style = MaterialTheme.typography.bodySmall,
                    color = palette.muted,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(
                        onClick = { iwownScanLauncher.launch(blePermissions()) },
                        enabled = iwownState != "syncing",
                    ) {
                        Text(if (iwownState == "scan") "扫描中…" else "扫描手环")
                    }
                    if (iwownState == "scan") {
                        TextButton(onClick = { IwownSdkManager.stopScan() }) { Text("停止扫描") }
                    }
                    if (iwownState == "connected" || iwownState == "syncing") {
                        TextButton(onClick = { IwownSdkManager.disconnect() }) { Text("断开") }
                    }
                }
                if (iwownState == "scan" && iwownScans.isEmpty()) {
                    Text("正在搜索附近手环…", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                }
                iwownScans.forEach { item ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(item.name, style = MaterialTheme.typography.bodyMedium)
                            Text(
                                "${item.address} · ${item.rssi} dBm",
                                style = MaterialTheme.typography.bodySmall,
                                color = palette.muted,
                            )
                        }
                        TextButton(onClick = { IwownSdkManager.connect(item.name, item.address) }) {
                            Text("连接")
                        }
                    }
                }
                iwownDevice?.let { info ->
                    Text(
                        listOfNotNull(
                            info.model?.let { "型号 $it" },
                            info.version?.let { "固件 $it" },
                            info.sn?.let { "SN $it" },
                            info.battery?.let { "电量 ${it}%" + if (info.charging) "（充电中）" else "" },
                        ).joinToString(" · ").ifEmpty { "已连接" },
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(
                        onClick = { IwownSdkManager.startHistorySync(3) },
                        enabled = iwownState == "connected" || iwownState == "syncing",
                    ) {
                        Text(if (iwownState == "syncing") "历史同步中…" else "同步历史 3 天")
                    }
                    Button(
                        onClick = {
                            if (iwownCapturing) {
                                IwownSdkManager.stopSensorCapture()
                                iwownCapturing = false
                            } else {
                                IwownSdkManager.startSensorCapture()
                                iwownCapturing = true
                            }
                        },
                        enabled = iwownState == "connected" || iwownState == "syncing",
                    ) {
                        Text(if (iwownCapturing) "停止采集" else "采集原始信号 20 秒")
                    }
                    Button(
                        onClick = {
                            if (iwownHeartMeasuring) {
                                IwownSdkManager.stopHeartMeasure()
                                iwownHeartMeasuring = false
                            } else {
                                IwownSdkManager.measureHeartRate()
                                iwownHeartMeasuring = true
                            }
                        },
                        enabled = iwownState == "connected" || iwownState == "syncing",
                    ) {
                        Text(if (iwownHeartMeasuring) "停止心率测量" else "实时心率测量")
                    }
                }
                if (iwownEvent.isNotEmpty()) {
                    Text(
                        "最近事件：$iwownEvent",
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.mint,
                    )
                }
            }
        }

        }
        if (mode == 2) {
        // ---------- 本地数据 ----------
        Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("本地数据", style = MaterialTheme.typography.titleMedium)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = goalText,
                        onValueChange = { goalText = it },
                        label = { Text("睡眠目标（小时）") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = {
                        val value = goalText.toFloatOrNull()
                        if (value != null && value in 1f..14f) {
                            scope.launch { prefs.setSleepGoalHours(value) }
                            message = "睡眠目标已保存：$value 小时"
                        } else {
                            message = "请输入 1-14 之间的小时数"
                        }
                    }) {
                        Text("保存")
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TextButton(onClick = {
                        scope.launch {
                            try {
                                val records = db.sleepRecordDao().all()
                                    .map { SleepRecordMapper.toDomain(it) }
                                val text = SleepBackup.export(
                                    records,
                                    LocalDateTime.now()
                                        .format(java.time.format.DateTimeFormatter.ISO_LOCAL_DATE_TIME),
                                )
                                val file = File(
                                    context.cacheDir,
                                    "tongshu-sleep-backup-${System.currentTimeMillis()}.json",
                                )
                                file.writeText(text)
                                message = "已导出到：${file.absolutePath}"
                            } catch (e: Exception) {
                                message = "导出失败：${e.message}"
                            }
                        }
                    }) {
                        Text("备份导出")
                    }
                    TextButton(onClick = {
                        importLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                    }) {
                        Text("备份导入")
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TextButton(onClick = { confirmDelete = "sample" }) {
                        Text("删除示例数据", color = palette.rose)
                    }
                    TextButton(onClick = { confirmDelete = "all" }) {
                        Text("删除全部数据", color = palette.rose)
                    }
                }
            }
        }

        }
        if (mode == 0) {
        // ---------- 设备体征历史 ----------
        Card(modifier = Modifier.fillMaxWidth(), shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp), colors = androidx.compose.material3.CardDefaults.cardColors(containerColor = palette.surface)) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text("设备体征历史", style = MaterialTheme.typography.titleMedium)
                val visible = if (focus != null && gattStatus.connected) vitals.filter { it.deviceId == focus } else vitals
                Text(if (focus != null && gattStatus.connected) "当前设备" else "全部设备", color = palette.muted)
                if (visible.isEmpty()) {
                    Text(
                        "暂无设备读数。连接标准 GATT 设备后自动记录。",
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.muted,
                    )
                }
                visible.take(50).forEach { vital ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            "${vitalLabel(vital.kind)}（${vital.deviceId.takeLast(6)}）",
                            style = MaterialTheme.typography.bodySmall,
                        )
                        Text(
                            "${formatValue(vital.value)} ${vital.unit} · " +
                                formatDateTime(vital.recordAt),
                            style = MaterialTheme.typography.bodySmall,
                            color = palette.muted,
                        )
                    }
                }
            }
        }

        }
        message?.let { text ->
            Text(text, style = MaterialTheme.typography.bodySmall, color = palette.mint)
        }
    }

    confirmDelete?.let { action ->
        AlertDialog(
            onDismissRequest = { confirmDelete = null },
            title = {
                Text(if (action == "sample") "删除示例数据" else "删除全部睡眠数据")
            },
            text = {
                Text(
                    if (action == "sample") {
                        "将删除所有来源为示例的睡眠记录，删除后无法恢复。"
                    } else {
                        "将删除本地全部睡眠记录，删除后无法恢复。建议先导出备份。"
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val target = confirmDelete
                    confirmDelete = null
                    scope.launch {
                        try {
                            if (target == "sample") {
                                val sampleIds = db.sleepRecordDao().all()
                                    .filter { it.source == SleepSource.SAMPLE.key }
                                    .map { it.id }
                                sampleIds.forEach { db.sleepRecordDao().delete(it) }
                                message = "已删除 ${sampleIds.size} 条示例数据"
                            } else {
                                db.sleepRecordDao().deleteAll()
                                message = "已删除全部睡眠数据"
                            }
                        } catch (e: Exception) {
                            message = "删除失败：${e.message}"
                        }
                    }
                }) {
                    Text("删除", color = palette.rose)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = null }) { Text("取消") }
            },
        )
    }
}

private fun blePermissions(): Array<String> =
    if (android.os.Build.VERSION.SDK_INT >= 31) {
        arrayOf(
            Manifest.permission.BLUETOOTH_SCAN,
            Manifest.permission.BLUETOOTH_CONNECT,
        )
    } else {
        arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
    }

private fun vitalLabel(kind: String): String = when (kind) {
    "battery" -> "电量"
    "heart_rate" -> "心率"
    "blood_pressure_systolic" -> "收缩压"
    "blood_pressure_diastolic" -> "舒张压"
    "oxygen_saturation" -> "血氧"
    "pulse" -> "脉率"
    else -> kind
}

private fun formatValue(value: Double): String {
    val rounded = (value * 10).toLong() / 10.0
    return if (rounded == rounded.toLong().toDouble()) {
        rounded.toLong().toString()
    } else {
        rounded.toString()
    }
}

private fun formatDateTime(epochMs: Long): String =
    Instant.ofEpochMilli(epochMs).atZone(ZoneId.systemDefault()).toLocalDateTime()
        .format(DateTimeFormatter.ofPattern("MM-dd HH:mm"))
