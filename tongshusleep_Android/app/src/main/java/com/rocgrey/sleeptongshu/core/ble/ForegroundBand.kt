package com.rocgrey.sleeptongshu.core.ble

import android.content.Context
import com.rocgrey.sleeptongshu.core.data.AppDatabase
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

/** Own the standard GATT connection across navigation, never scan in the background. */
class ForegroundBand(context: Context, db: AppDatabase) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    val store = context.getSharedPreferences("known_wearables",0)
    private val state = context.getSharedPreferences("band_selection",0)
    val active = MutableStateFlow<String?>(null)
    val known = MutableStateFlow(store.all.keys.sorted())
    private var foreground = false
    private var retry: Job? = null
    private var name = ""
    val client = GattVitalsClient(context) { row ->
        scope.launch(Dispatchers.IO) { try { db.wearableVitalDao().insertAll(listOf(row)) } catch (e: Exception) { android.util.Log.w("Band", "保存采样失败") } }
    }
    init {
        scope.launch {
            client.status.map { it.connected }.distinctUntilChanged().collect { connected ->
                val id = active.value
                if (connected && id != null && foreground) {
                    store.edit().putString(id,name).apply()
                    state.edit().putString("last",id).putBoolean("paused",false).apply()
                    known.value = store.all.keys.sorted()
                    schedule()
                }
            }
        }
    }
    fun resume() { foreground=true; schedule() }
    fun stop() { foreground=false; retry?.cancel();client.stopScan();active.value=null;client.disconnect() }
    private fun schedule() {
        retry?.cancel()
        val id=state.getString("last",null) ?: return
        if (!foreground || state.getBoolean("paused",false) || !store.contains(id)) return
        retry=scope.launch {
            while (isActive && foreground) {
                if (!client.status.value.connected && !client.scanning.value && (active.value==null || active.value==id)) {
                    active.value=id; name=store.getString(id,null) ?: "设备"
                    runCatching { client.connect(id) }
                }
                delay(30000)
            }
        }
    }
    fun select(device: RememberedDevice) {
        retry?.cancel(); client.stopScan();client.disconnect()
        active.value=device.address; name=device.name
        runCatching { client.connect(device.address) }
    }
    fun pause() {
        state.edit().putBoolean("paused",true).apply()
        retry?.cancel();active.value=null;client.disconnect()
    }
    fun forget(id: String) {
        if (active.value==id) pause()
        if (state.getString("last",null)==id) state.edit().remove("last").apply()
        store.edit().remove(id).apply();known.value=store.all.keys.sorted()
    }
}
