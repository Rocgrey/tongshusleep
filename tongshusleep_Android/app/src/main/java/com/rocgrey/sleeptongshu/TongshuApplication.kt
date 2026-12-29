package com.rocgrey.sleeptongshu

import android.app.Application
import com.rocgrey.sleeptongshu.core.api.ApiClient
import com.rocgrey.sleeptongshu.core.auth.AccountStore
import com.rocgrey.sleeptongshu.core.auth.SessionStore
import com.rocgrey.sleeptongshu.core.classroom.ContentStore
import com.rocgrey.sleeptongshu.core.data.AppDatabase
import com.rocgrey.sleeptongshu.core.data.AppPreferences

/** 全局服务定位器：替代 iOS 的环境对象注入。 */
class AppContainer(app: Application) {
    val database: AppDatabase = AppDatabase.get(app)
    val band by lazy { com.rocgrey.sleeptongshu.core.ble.ForegroundBand(app.applicationContext, database) }
    val preferences: AppPreferences = AppPreferences(app)
    val sessionStore: SessionStore = SessionStore(app)
    val accountStore: AccountStore = AccountStore(sessionStore)

    private val appContext = app.applicationContext

    val apiClient: ApiClient = ApiClient(
        baseUrl = com.rocgrey.sleeptongshu.BuildConfig.SLEEP_API_BASE_URL,
        gatewayCode = com.rocgrey.sleeptongshu.BuildConfig.SLEEP_GATEWAY_SHARE_CODE,
        accessToken = null,
        onUnauthorized = { _, msg -> accountStore.invalidate(msg) },
    )

    val contentStore: ContentStore = ContentStore(appContext) { apiClient }
}

/** CompositionLocal 入口。 */
val LocalAppContainer = androidx.compose.runtime.staticCompositionLocalOf<AppContainer> {
    error("AppContainer 未提供")
}

class TongshuApplication : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        // 容器是基础对象构造（Room 仅 build、不打开库；偏好/会话均为 lazy），本身很轻。
        // 但用 runCatching 兜住，确保任何初始化异常都有日志、不静默崩。
        container = runCatching { AppContainer(this) }.getOrElse {
            android.util.Log.e("TongshuApp", "AppContainer init failed", it)
            throw it
        }

        // ---- 启动链加固：以下每一项都用 runCatching 隔离 ----
        // 关键：BLE SDK 加载 native so 失败时抛的是 Error（UnsatisfiedLinkError /
        // NoClassDefFoundError），catch(Exception) 抓不住，会击穿进程导致"打开即闪退"。
        // runCatching 捕获 Throwable，含 Error，确保 SDK 初始化失败不影响 App 其他功能。
        runCatching {
            com.rocgrey.sleeptongshu.core.ble.IwownSdkManager.attach(container)
            com.rocgrey.sleeptongshu.core.ble.IwownSdkManager.init(this)
        }.onFailure { android.util.Log.e("TongshuApp", "Iwown SDK init failed", it) }

        runCatching {
            container.accountStore.initialize { token, onUnauthorized ->
                ApiClient(
                    baseUrl = com.rocgrey.sleeptongshu.BuildConfig.SLEEP_API_BASE_URL,
                    gatewayCode = com.rocgrey.sleeptongshu.BuildConfig.SLEEP_GATEWAY_SHARE_CODE,
                    accessToken = token,
                    onUnauthorized = onUnauthorized,
                )
            }
        }.onFailure { android.util.Log.e("TongshuApp", "accountStore init failed", it) }

        // 安装本地提醒（对应 iOS ReminderService.install）
        runCatching {
            com.rocgrey.sleeptongshu.core.reminders.ReminderScheduler.install(this)
        }.onFailure { android.util.Log.e("TongshuApp", "reminder install failed", it) }
    }
}
