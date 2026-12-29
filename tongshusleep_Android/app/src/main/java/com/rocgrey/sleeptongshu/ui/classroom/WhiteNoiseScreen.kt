package com.rocgrey.sleeptongshu.ui.classroom

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rocgrey.sleeptongshu.core.audio.WhiteNoisePlayer
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette

private data class Sound(val title:String,val description:String,val credit:String)
@Composable fun WhiteNoiseScreen() {
    val context = LocalContext.current
    val p = WhiteNoisePlayer
    val palette = LocalSleepPalette.current
    val library = remember {
        val catalog = org.json.JSONArray(context.assets.open("SleepAudioCatalog.json").bufferedReader().use { it.readText() })
        List(22) { i ->
            val row = catalog.getJSONObject(i)
            Sound(row.getString("title"),row.getString("descriptor"),row.getString("artist")+" · "+row.getString("license"))
        } + listOf(Sound("柔和粉噪","减弱高频","本地合成"), Sound("深沉棕噪","平稳低频","本地合成"))
    }
    val playing by p.isPlaying.collectAsStateWithLifecycle()
    val loading by p.loading.collectAsStateWithLifecycle()
    val selected by p.selected.collectAsStateWithLifecycle()
    val volume by p.volume.collectAsStateWithLifecycle()
    val left by p.remainingSeconds.collectAsStateWithLifecycle()
    val smart by p.smart.collectAsStateWithLifecycle()
    val status by p.smartStatus.collectAsStateWithLifecycle()
    val error by p.error.collectAsStateWithLifecycle()
    val minutes by p.duration.collectAsStateWithLifecycle()
    var category by rememberSaveable { mutableStateOf(0) }
    LaunchedEffect(Unit) { p.configure(context) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Text("音乐与白噪音",style=MaterialTheme.typography.headlineSmall,color=palette.ink)
        Card(Modifier.fillMaxWidth(),colors=CardDefaults.cardColors(containerColor=palette.surface)) {
            Column(Modifier.padding(16.dp)) {
                Text(library[selected].title,style=MaterialTheme.typography.titleLarge,color=palette.ink)
                Text(library[selected].credit,color=palette.muted)
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    Button(enabled=!loading,onClick={ if (playing) p.pause() else if (left!=null) p.resume() else p.start(context,minutes) }) {
                        Text(when { loading -> "准备中"; playing -> "暂停"; left!=null -> "继续"; else -> "播放" })
                    }
                    OutlinedButton(onClick={p.stop()}) { Text("停止") }
                    left?.let { Text(p.formatRemaining(it),color=palette.ink) }
                }
                Slider(value=volume,onValueChange={p.volume.value=it})
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    listOf(5,15,30,45,60,90).forEach { m -> FilterChip(minutes==m,{p.changeDuration(m)},{Text("$m 分钟")}) }
                }
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Text("智能入睡停播",Modifier.weight(1f),color=palette.ink)
                    Switch(smart,{p.configure(context,it)})
                }
                if (smart && status.isNotBlank()) Text(status,color=palette.muted)
                if (error.isNotEmpty()) Text(error,color=palette.rose)
            }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(5.dp)) {
            listOf("全部声音","降频放松","屏蔽噪音","安抚情绪").forEachIndexed { i,title -> FilterChip(category==i,{category=i},{Text(title)}) }
        }
        library.forEachIndexed { id,sound ->
            val group = when(id) { 0,1,4,5,8,10 -> 1; 12,13,14,17,18,19,20,21,22,23 -> 2; else -> 3 }
            if (category==0 || category==group) {
                Card(Modifier.fillMaxWidth().clickable {
                    if (id!=selected || left==null) p.start(context,minutes,id) else if (playing) p.pause() else p.resume()
                },colors=CardDefaults.cardColors(containerColor=if(id==selected) palette.mint.copy(alpha=.18f) else palette.surface)) {
                    Row(Modifier.padding(16.dp),verticalAlignment=Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) { Text(sound.title,color=palette.ink); Text(sound.description,style=MaterialTheme.typography.bodySmall,color=palette.muted) }
                        Text(if(id==selected && playing) "暂停" else "播放",color=palette.ink)
                    }
                }
            }
        }
    }
}
