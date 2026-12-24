package com.rocgrey.sleeptongshu.ui.relax

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette

/** 与 iOS GroveProductsView 同口径：掌心安睡仪商品与购买。 */
@Composable
fun ProductsScreen() {
    val palette = LocalSleepPalette.current
    val container = LocalAppContainer.current
    val context = LocalContext.current
    val products = container.contentStore.products()

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("掌心安睡仪", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = palette.ink)
        Text("商品与购买 · 来自平台的已发布商品", style = MaterialTheme.typography.bodySmall, color = palette.muted)
        if (products.isEmpty()) {
            Text("暂无已发布商品，商品发布后会在这里展示。", style = MaterialTheme.typography.bodyMedium, color = palette.muted)
        } else {
            products.forEach { item ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = palette.surface),
                    shape = RoundedCornerShape(14.dp),
                ) {
                    Column(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(item.title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)
                        item.summary?.takeIf { it.isNotBlank() }?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = palette.muted) }
                        item.body?.takeIf { it.isNotBlank() }?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = palette.muted) }
                        item.externalUrl?.takeIf { it.isNotBlank() }?.let { url ->
                            Button(onClick = {
                                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
                            }, modifier = Modifier.fillMaxWidth()) { Text("前往购买（京东）") }
                        }
                    }
                }
            }
        }
        Text("购买将在京东完成", style = MaterialTheme.typography.labelSmall, color = palette.muted)
        Spacer(Modifier.height(12.dp))
    }
}
