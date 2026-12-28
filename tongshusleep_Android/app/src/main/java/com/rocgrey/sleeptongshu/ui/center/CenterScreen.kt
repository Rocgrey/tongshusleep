package com.rocgrey.sleeptongshu.ui.center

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
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.rocgrey.sleeptongshu.LocalRootNav
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette

/** 与 iOS GroveCenterView 同口径：用户中心聚合入口。 */
@Composable
fun CenterScreen() {
    val palette = LocalSleepPalette.current
    val nav = LocalRootNav.current

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text("用户中心", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)

        CenterRow(
            title = "我的账号",
            subtitle = "账号资料与健康记录同步",
            icon = Icons.Filled.Person,
            wash = palette.mint.copy(alpha = 0.18f),
            tint = palette.mint,
            palette = palette,
        ) { nav.navigate("account") }

        CenterRow(
            title = "监测与设备",
            subtitle = "设备连接、手机监测与本地数据",
            icon = Icons.Filled.MonitorHeart,
            wash = palette.mint.copy(alpha = 0.18f),
            tint = palette.mint,
            palette = palette,
        ) { nav.navigate("monitoring") }

        CenterRow(
            title = "睡眠会员",
            subtitle = "月卡 · 年卡 · 永久会员，与官网权益同步",
            icon = Icons.Filled.WorkspacePremium,
            wash = palette.awake.copy(alpha = 0.18f),
            tint = palette.awake,
            palette = palette,
        ) { nav.navigate("membership") }

        CenterRow(
            title = "睡眠趋势",
            subtitle = "按来源查看睡眠时长与变化",
            icon = Icons.Filled.AutoAwesome,
            wash = palette.awake.copy(alpha = 0.18f),
            tint = palette.awake,
            palette = palette,
        ) { nav.navigate("trends") }

        Text("记录与设备", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = palette.muted, modifier = Modifier.padding(top = 8.dp))
        CenterRow(
            title = "身体状态",
            subtitle = "从系统健康读取真实记录",
            icon = Icons.Filled.Favorite,
            wash = palette.rose.copy(alpha = 0.16f),
            tint = palette.rose,
            palette = palette,
        ) { nav.navigate("health") }

        Text("为自己设定节奏", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = palette.muted, modifier = Modifier.padding(top = 8.dp))
        CenterRow(
            title = "睡眠计划与提醒",
            subtitle = "每日内容、睡前时间与通知设置",
            icon = Icons.Filled.Schedule,
            wash = palette.deep.copy(alpha = 0.14f),
            tint = palette.deep,
            palette = palette,
        ) { nav.navigate("account") }

        CenterRow(
            title = "设置",
            subtitle = "外观与本机存储",
            icon = Icons.Filled.Settings,
            wash = palette.deep.copy(alpha = 0.14f),
            tint = palette.deep,
            palette = palette,
        ) { nav.navigate("account") }

        Spacer(Modifier.height(8.dp))
        Text("晚上好 · ${com.rocgrey.sleeptongshu.BuildConfig.VERSION_NAME}", style = MaterialTheme.typography.labelSmall, color = palette.muted, modifier = Modifier.fillMaxWidth())
    }
}

@Composable
private fun CenterRow(
    title: String,
    subtitle: String,
    icon: ImageVector,
    wash: androidx.compose.ui.graphics.Color,
    tint: androidx.compose.ui.graphics.Color,
    palette: com.rocgrey.sleeptongshu.ui.theme.SleepPalette,
    onClick: () -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = palette.surface),
        shape = RoundedCornerShape(16.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column(
                modifier = Modifier.size(46.dp).clip(RoundedCornerShape(12.dp)).background(wash),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) { Icon(icon, contentDescription = null, tint = tint) }
            Column(modifier = Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)
                Text(subtitle, style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }
            Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = palette.muted)
        }
    }
}
