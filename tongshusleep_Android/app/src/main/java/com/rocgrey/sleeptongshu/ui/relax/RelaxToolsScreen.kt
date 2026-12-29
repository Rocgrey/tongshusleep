package com.rocgrey.sleeptongshu.ui.relax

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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.PlayCircle
import androidx.compose.material.icons.filled.SelfImprovement
import androidx.compose.material.icons.filled.ShoppingBag
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.LocalRootNav
import com.rocgrey.sleeptongshu.core.api.ClassroomItem
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette

/** 与 iOS GroveRelaxView 同口径：助眠工具聚合页。 */
@Composable
fun RelaxToolsScreen() {
    val palette = LocalSleepPalette.current
    val container = LocalAppContainer.current
    val nav = LocalRootNav.current
    val relaxItems = container.contentStore.relaxItems()
    val products = container.contentStore.products()

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text("助眠工具", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)

        RelaxCard(
            title = "4-7-8 呼吸",
            subtitle = "跟着声音，慢下来",
            icon = { Icon(Icons.Filled.SelfImprovement, contentDescription = null, tint = palette.teal) },
            trailing = { Icon(Icons.Filled.PlayCircle, contentDescription = null, tint = palette.teal) },
            palette = palette,
        ) { nav.navigate("breathing") }

        RelaxCard(
            title = "掌心安睡仪",
            subtitle = "介绍 · 使用 · 购买",
            icon = { Icon(Icons.Filled.ShoppingBag, contentDescription = null, tint = palette.awake) },
            trailing = { Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = palette.muted) },
            palette = palette,
        ) { nav.navigate("products") }

        RelaxCard(
            title = "音乐与白噪音",
            subtitle = "白噪音 · 定时与入睡停播",
            icon = { Icon(Icons.Filled.PlayCircle, contentDescription = null, tint = palette.rem) },
            trailing = { Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = palette.muted) },
            palette = palette,
        ) { nav.navigate("noise") }

        RelaxCard(
            title = "晚安时刻",
            subtitle = "睡前放松与引导",
            icon = { Icon(Icons.Filled.SelfImprovement, contentDescription = null, tint = palette.mint) },
            trailing = { Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = palette.muted) },
            palette = palette,
        ) { nav.navigate("goodnight") }

        // 与 iOS GroveRelaxView 一致：展示 kind 为 noise/breathing/goodnight/story 的内容条目
        val extra = relaxItems.filter { it.kind in setOf("noise", "breathing", "goodnight", "story") }
        if (extra.isNotEmpty()) {
            Text("放松内容", style = MaterialTheme.typography.titleMedium, color = palette.ink)
            extra.forEach { item -> RelaxContentTile(item, palette) { nav.navigate("classroom/article/${item.id}") } }
        }

        if (products.isNotEmpty()) {
            Text("精选商品", style = MaterialTheme.typography.titleMedium, color = palette.ink)
            products.take(3).forEach { item -> RelaxContentTile(item, palette) { nav.navigate("classroom/article/${item.id}") } }
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun RelaxCard(
    title: String,
    subtitle: String,
    icon: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
    palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette,
    onClick: () -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = palette.surface),
        shape = RoundedCornerShape(16.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column(
                modifier = Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).background(palette.background),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) { icon() }
            Column(modifier = Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)
                Text(subtitle, style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            trailing()
        }
    }
}

@Composable
private fun RelaxContentTile(
    item: ClassroomItem,
    palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette,
    onClick: () -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = palette.surface),
        shape = RoundedCornerShape(14.dp),
    ) {
        Column(modifier = Modifier.fillMaxWidth().padding(14.dp)) {
            Text(item.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = palette.ink)
            item.summary?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = palette.muted, maxLines = 2)
            }
        }
    }
}
