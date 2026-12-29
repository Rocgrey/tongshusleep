package com.rocgrey.sleeptongshu.ui.center

import android.content.Intent
import android.net.Uri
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rocgrey.sleeptongshu.LocalAppContainer
import com.rocgrey.sleeptongshu.LocalRootNav
import com.rocgrey.sleeptongshu.core.auth.AccountState
import com.rocgrey.sleeptongshu.ui.theme.LocalSleepPalette
import kotlinx.coroutines.launch
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Serializable
private data class MembershipPlanDto(
    val id: String,
    val title: String,
    val price: Int,
    val days: Int? = null,
)

@Serializable
internal data class MembershipStatusDto(
    @SerialName("user_id") val userId: Long,
    val active: Boolean = false,
    val plan: String? = null,
    @SerialName("expires_at") val expiresAt: Double? = null,
    val title: String? = null,
    @SerialName("phone_verified") val phoneVerified: Boolean = false,
    @SerialName("has_phone") val hasPhone: Boolean = false,
    @SerialName("sync_message") val syncMessage: String? = null,
)

internal fun MembershipStatusDto.validNow() = active &&
    (expiresAt?.let { it > System.currentTimeMillis() / 1000.0 } ?: (plan == "lifetime"))

internal suspend fun currentMembership(store: com.rocgrey.sleeptongshu.core.auth.AccountStore): MembershipStatusDto {
    val owner = store.state.value as? AccountState.SignedIn ?: error("请先登录")
    val result = store.client.get<MembershipStatusDto>("membership/me")
    check(store.state.value == owner && result.userId == owner.session.user.id) { "登录账号已变化，请重试" }
    return result
}

private val json = Json { ignoreUnknownKeys = true }

private fun statusTitle(status: MembershipStatusDto?): String {
    val s = status ?: return "睡眠会员"
    val active = s.validNow()
    if (!active) return "普通会员"
    return s.title?.takeIf { it.isNotBlank() }
        ?: when (s.plan) {
            "lifetime" -> "永久会员"
            "year" -> "年卡会员"
            "month" -> "月卡会员"
            else -> "睡眠会员"
        }
}

/** 与 iOS MembershipView 同口径：与官网共享会员权益，购买跳转官网 #pricing。 */
@Composable
fun MembershipScreen() {
    val palette = LocalSleepPalette.current
    val container = LocalAppContainer.current
    val nav = LocalRootNav.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val state by container.accountStore.state.collectAsStateWithLifecycle()
    val signedIn = state is AccountState.SignedIn

    var requestId by remember(state) { mutableStateOf("") }
    var status by remember(state) { mutableStateOf<MembershipStatusDto?>(null) }
    var plans by remember { mutableStateOf<List<MembershipPlanDto>>(emptyList()) }
    var message by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(false) }
    var code by remember { mutableStateOf("") }
    var countdown by remember { mutableIntStateOf(0) }

    fun refresh() {
        if (!signedIn) return
        scope.launch {
            loading = true; message = null
            runCatching {
                val me = currentMembership(container.accountStore)
                status = me
                message = me.syncMessage
            }.onFailure { message = it.message ?: "同步会员失败，请稍后重试" }
            runCatching {
                val p = json.decodeFromString<kotlinx.serialization.json.JsonObject>(
                    container.accountStore.client.request("GET", "membership/plans"),
                )
                val items = p["items"] as? kotlinx.serialization.json.JsonArray
                plans = items?.mapNotNull { el ->
                    runCatching { json.decodeFromJsonElement(MembershipPlanDto.serializer(), el) }.getOrNull()
                } ?: emptyList()
            }.onFailure { /* 套餐拉取失败不阻塞会员状态展示 */ }
            loading = false
        }
    }

    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME) { refresh() }

    LaunchedEffect(countdown) {
        if (countdown <= 0) return@LaunchedEffect
        kotlinx.coroutines.delay(1000)
        countdown--
    }

    fun openCheckout(planId: String) {
        val url = "https://sleep.tongshugene.net/?app_checkout=1&plan=$planId#pricing"
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            .onFailure { message = "无法打开浏览器，请手动访问官网" }
    }

    fun requestCode() {
        scope.launch {
            loading = true; message = null
            runCatching {
                val result = container.accountStore.client.request("POST", "membership/phone/request", "{}")
                requestId = org.json.JSONObject(result).getString("request_id")
                countdown = 60
                message = "验证码已发送，请查收短信"
            }.onFailure { message = it.message ?: "发送验证码失败" }
            loading = false
        }
    }

    fun confirmCode() {
        if (code.length != 6) return
        scope.launch {
            loading = true; message = null
            runCatching {
                container.accountStore.client.request(
                    "POST",
                    "membership/phone/confirm",
                    org.json.JSONObject().put("request_id", requestId).put("code", code).toString(),
                )
                code = ""
                message = "验证成功，正在同步会员权益"
                refresh()
            }.onFailure { message = it.message ?: "验证失败" }
            loading = false
        }
    }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        message?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = if (it.contains("成功") || it.contains("已发送")) palette.mint else palette.rose)
        }
        if (!signedIn) {
            Text("登录查看会员", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold, color = palette.ink)
            Button(onClick = { nav.navigate("account") }, modifier = Modifier.fillMaxWidth()) { Text("登录查看会员") }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                OutlinedButton(onClick = { refresh() }, modifier = Modifier.weight(1f), enabled = !loading) { Text("同步权益") }

            }
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = palette.surface),
                shape = RoundedCornerShape(16.dp),
            ) {
                Column(modifier = Modifier.fillMaxWidth().padding(18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(statusTitle(status), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = palette.awake)
                    val exp = status?.expiresAt
                    if (status?.plan == "lifetime" && status?.validNow() == true) {
                        Text("长期有效", style = MaterialTheme.typography.bodyMedium, color = palette.muted)
                    } else if (exp != null && exp > 0) {
                        Text(
                            "有效期至 " + SimpleDateFormat("yyyy-MM-dd", Locale.CHINESE).format(Date((exp * 1000).toLong())),
                            style = MaterialTheme.typography.bodySmall, color = palette.muted,
                        )
                    }
                    Text("完整视频课程 · 新增内容", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                }
            }

            // 手机号验证码同步官网会员
            Text("网站与 App，同一手机号共享会员", color = palette.ink)
            if (status?.hasPhone == true && status?.phoneVerified == false) {
                Text("若一直使用旧登录，请先用同一手机号重新登录；仅未验证的账号需要短信核验。", color = palette.muted)
                Text("验证手机号，同步已有会员", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = palette.ink)
                OutlinedTextField(
                    value = code,
                    onValueChange = { code = it.filter { c -> c.isDigit() }.take(6) },
                    label = { Text("6 位短信验证码") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(onClick = { confirmCode() }, enabled = requestId.isNotEmpty() && code.length == 6 && !loading, modifier = Modifier.weight(1f)) { Text("验证并同步") }
                    OutlinedButton(onClick = { requestCode() }, enabled = countdown <= 0 && !loading, modifier = Modifier.weight(1f)) {
                        Text(if (countdown > 0) "$countdown 秒后可重发" else "获取短信验证码")
                    }
                }
            } else if (status?.hasPhone == false) {
                Text("此账号尚未绑定手机号，请联系管理员核实绑定。", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            }

            Text("在官网完成付款后，使用相同手机号登录 App；返回此页会同步会员权益。", style = MaterialTheme.typography.bodySmall, color = palette.muted)
            Text("月卡和年卡按官网连续订阅规则续费；永久会员长期有效。价格、续费和退款规则以官网说明为准。", style = MaterialTheme.typography.bodySmall, color = palette.muted)

            Text("会员方案", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = palette.ink)
            plans.forEach { plan ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = palette.surface),
                    shape = RoundedCornerShape(14.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(plan.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = palette.ink)
                            Text("¥${plan.price}", style = MaterialTheme.typography.titleMedium, color = palette.awake)
                        }
                        Button(onClick = { openCheckout(plan.id) }) { Text("去官网购买") }
                    }
                }
            }
            if (plans.isEmpty()) {
                OutlinedButton(onClick = { openCheckout("month") }, modifier = Modifier.fillMaxWidth()) { Text("前往官网查看会员方案") }
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}
