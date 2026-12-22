package com.rocgrey.sleeptongshu.core.auth

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/** 与 iOS KeychainAccountStorage 对齐：仅本机、解锁后可读。 */
@Serializable
data class SavedSession(
    val user: MeUser,
    val accessToken: String,
    val expiresAt: Long,
)

@Serializable
data class MeUser(
    val id: Long,
    val username: String,
    val email: String? = null,
    val phone: String? = null,
    val createdAt: String? = null,
)

@Serializable
private data class StoredAccount(
    val serviceId: String,
    val session: SavedSession,
)

class SessionStore(context: Context) {
    private val json = Json { ignoreUnknownKeys = true }
    private val appContext = context.applicationContext

    /**
     * 会话存储：优先加密存储；若设备 keystore 不可用（部分国产 ROM / 无 TEE），
     * MasterKey 或 EncryptedSharedPreferences 会抛异常甚至 Error，这里降级为普通
     * SharedPreferences，保证账号功能可用且不闪退。
     */
    private val prefs: SharedPreferences by lazy {
        runCatching {
            val masterKey = MasterKey.Builder(appContext)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()
            EncryptedSharedPreferences.create(
                appContext,
                "tongshu_account_session_v1",
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            )
        }.getOrElse {
            android.util.Log.w("SessionStore", "加密存储不可用，降级为普通存储", it)
            appContext.getSharedPreferences("tongshu_account_session_plain", Context.MODE_PRIVATE)
        }
    }

    fun load(): SavedSession? = try {
        prefs.getString(KEY, null)?.let { json.decodeFromString<StoredAccount>(it).session }
    } catch (_: Throwable) {
        null
    }

    fun save(serviceId: String, session: SavedSession) {
        runCatching {
            prefs.edit().putString(KEY, json.encodeToString(StoredAccount(serviceId, session))).apply()
        }.onFailure { android.util.Log.w("SessionStore", "保存会话失败", it) }
    }

    fun clear() {
        runCatching {
            prefs.edit().remove(KEY).apply()
        }.onFailure { android.util.Log.w("SessionStore", "清除会话失败", it) }
    }

    companion object {
        private const val KEY = "session-v1"
        const val SERVICE_ID = "tongshusleep-android"
    }
}
