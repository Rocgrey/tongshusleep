@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.rocgrey.sleeptongshu.ui.sleep

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.core.data.WearableVitalEntity as Vital
import com.rocgrey.sleeptongshu.core.sleep.SleepRecord
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import java.time.*
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt

private val titles = mapOf("heart_rate" to "心率", "oxygen_saturation" to "血氧", "stress" to "压力", "hrv_sdnn" to "HRV · SDNN", "hrv" to "HRV")
private fun Vital.valid() = value.isFinite() && when(kind) {
    "heart_rate" -> value in 20.0..250.0
    "oxygen_saturation", "stress" -> value in 1.0..100.0
    "hrv_sdnn", "hrv" -> value > 0 && value < 255
    else -> false
}
private fun Vital.date() = Instant.ofEpochMilli(recordAt).atZone(ZoneId.systemDefault()).toLocalDate()
private val stamp = DateTimeFormatter.ofPattern("MM/dd HH:mm").withZone(ZoneId.systemDefault())
private fun shown(x: Double) = "%.1f".format(x).removeSuffix(".0")

@Composable
fun SignalHistory(night: SleepRecord?, day: LocalDate) {
    val app = LocalAppContainer.current
    val p = LocalSleepPalette.current
    val rows by remember(app) { app.database.wearableVitalDao().observeSignals() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val active by app.band.active.collectAsStateWithLifecycle()
    val status by app.band.client.status.collectAsStateWithLifecycle()
    var manual by remember { mutableStateOf<String?>(null) }
    val all = remember(rows, day) { rows.filter { it.valid() && it.date() <= day }.distinctBy { Triple(it.deviceId,it.kind,it.recordAt) } }
    val ids = all.map { it.deviceId }.distinct()
    val id = manual?.takeIf { it in ids } ?: (if (status.connected) active else null) ?: ids.firstOrNull()
    val readings = all.filter { it.deviceId == id }
    var detail by remember(day,id) { mutableStateOf<String?>(null) }
    var menu by remember { mutableStateOf(false) }
    val pulse = night?.heartSamples.orEmpty().filter { it.bpm in 20.0..250.0 }.sortedBy { it.at }
    Row(Modifier.fillMaxWidth()) {
        listOf("平均心率" to (night?.averageHeartRate ?: pulse.takeIf { it.isNotEmpty() }?.map { it.bpm }?.average()), "平均血氧" to night?.averageSpO2, "呼吸率" to night?.averageRespiratoryRate).forEachIndexed { i, (title,value) ->
            val tint = listOf(p.rose,p.deep,p.teal)[i]
            Column(Modifier.weight(1f).clickable { detail = title }.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Icon(listOf(Icons.Filled.Favorite,Icons.Filled.WaterDrop,Icons.Filled.Air)[i], null, Modifier.size(18.dp), tint = tint)
                Text("$title ›", fontSize = 12.sp, color = p.muted)
                Text(value?.let { shown(it) + if(i == 1) "%" else " 次/分" } ?: "—", color = p.ink, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            }
        }
    }
    if (ids.isNotEmpty() || id != null) {
        HorizontalDivider(color = p.line)
        Box {
            TextButton(onClick = { menu = true }, enabled = ids.isNotEmpty()) { Text("设备记录 · ${id?.takeLast(5)}  ⌄") }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                ids.forEach { key -> DropdownMenuItem(text = { Text("设备 · ${key.takeLast(5)}") }, onClick = { manual = key; menu = false }) }
            }
        }
        if (readings.isEmpty()) Text("当前设备暂无有效采样", color = p.muted)
        readings.distinctBy { it.kind }.sortedBy { titles.keys.indexOf(it.kind) }.chunked(2).forEach { pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                pair.forEach { v ->
                    val count = readings.count { it.kind == v.kind && it.date() == v.date() }
                    Column(Modifier.weight(1f).background(p.teal.copy(alpha=.065f),RoundedCornerShape(16.dp)).clickable { detail = v.kind }.padding(12.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text("${titles[v.kind]}  ›", color = p.teal, fontWeight = FontWeight.SemiBold)
                        Text("${shown(v.value)} ${v.unit}", fontSize = 19.sp, color = p.ink)
                        Text(stamp.format(Instant.ofEpochMilli(v.recordAt)), fontSize = 12.sp, color = p.muted)
                        if (v.kind == "stress") Text("当日${count}次", color = p.muted, fontSize = 12.sp)
                    }
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
    detail?.let { key ->
        ModalBottomSheet(onDismissRequest = { detail = null }, containerColor = p.surface, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(titles[key] ?: "这一晚 · $key", fontWeight = FontWeight.Bold, fontSize = 22.sp, color = p.ink)
                if (key in titles) {
                    val series = readings.filter { it.kind == key }
                    var period by remember { mutableStateOf(0) }
                    var end by remember { mutableStateOf(series.firstOrNull()?.date() ?: day) }
                    val n = listOf(1L,7L,30L)[period]
                    val start = end.minusDays(n-1)
                    TongshuSegmented(listOf("日","周","月"),period,{period=it})
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = {end=end.minusDays(n)}) { Icon(Icons.Filled.ChevronLeft,"上一时段") }
                        Text(if (n==1L) "$end" else "$start 至 $end", Modifier.weight(1f), fontSize = 13.sp)
                        IconButton(enabled = end < day, onClick = {end=minOf(day,end.plusDays(n))}) { Icon(Icons.Filled.ChevronRight,"下一时段") }
                    }
                    val range = series.filter { it.date() in start..end }.sortedBy { it.recordAt }
                    Text("设备 ${id?.takeLast(5)} · ${range.size} 次有效采样", color = p.muted)
                    SignalPlot(range.map { it.recordAt to it.value },series.firstOrNull()?.unit.orEmpty(),key == "stress")
                } else if (key == "平均心率" && pulse.isNotEmpty()) {
                    Text("$day · ${pulse.size} 次心率采样",color=p.muted)
                    SignalPlot(pulse.map { it.at to it.bpm },"次/分",false)
                } else {
                    Text("本晚没有可绘制的逐次采样。概览只展示该条睡眠记录已有的均值，缺失时显示 —，不从其他设备推算。",color=p.muted)
                }
                TextButton(onClick = {detail=null}) { Text("完成") }
            }
        }
    }
}

@Composable
private fun SignalPlot(points: List<Pair<Long,Double>>, unit: String, stress: Boolean) {
    val p = LocalSleepPalette.current
    if (points.isEmpty()) { Text("这段时间暂无有效采样",color=p.muted); return }
    val values = points.map { it.second }
    val low = values.minOrNull()!!; val high = values.maxOrNull()!!
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
        listOf("平均" to values.average(),"最低" to low,"最高" to high).forEach { (name,x) ->
            Column { Text(name,color=p.muted); Text("${shown(x)} $unit",fontWeight=FontWeight.SemiBold,color=p.ink) }
        }
    }
    val first=points.first().first; val last=points.last().first
    Canvas(Modifier.fillMaxWidth().height(168.dp).padding(6.dp)) {
        repeat(5) { val y=size.height*it/4;drawLine(p.line,Offset(0f,y),Offset(size.width,y)) }
        points.forEach { (time,value) ->
            val x = if (last==first) .5f else (time-first).toFloat()/(last-first)
            val y = if (stress) value/100 else (value-low+3)/(high-low+6)
            drawCircle(p.teal,3.dp.toPx(),Offset(x*size.width,(1-y.toFloat())*size.height))
        }
    }
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
        listOf(first,last).forEach { Text(stamp.format(Instant.ofEpochMilli(it)),color=p.muted,fontSize=12.sp) }
    }
    if (stress) {
        Text("压力分布 · 按采样次数，不代表持续时间",color=p.muted)
        listOf("放松","正常","中","高").forEachIndexed { i,label ->
            val count=values.count { (when { it<30 -> 0;it<60 -> 1;it<80 -> 2;else -> 3 })==i }
            Text("$label    ${(100.0*count/values.size).roundToInt()}%   ·   $count 次",color=p.ink)
        }
    }
}
