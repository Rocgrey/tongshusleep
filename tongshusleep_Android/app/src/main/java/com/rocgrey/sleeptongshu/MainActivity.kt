package com.rocgrey.sleeptongshu

import android.os.Bundle
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.Role
import androidx.compose.material3.Surface
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.Quiz
import androidx.compose.material.icons.filled.SelfImprovement
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.TopAppBar
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.rocgrey.sleeptongshu.ui.monitoring.MonitoringScreen
import com.rocgrey.sleeptongshu.ui.health.HealthOverviewScreen
import com.rocgrey.sleeptongshu.ui.sleep.SleepDashboardScreen
import com.rocgrey.sleeptongshu.ui.trends.TrendsScreen
import com.rocgrey.sleeptongshu.ui.classroom.SleepClassroomScreen
import kotlinx.coroutines.launch

/** 与 iOS 0.6.23 SleepTab 枚举一致的五个 Tab。 */
enum class SleepTab(val route: String, val labelRes: Int, val icon: ImageVector) {
    SLEEP("sleep", R.string.tab_sleep, Icons.Filled.Bedtime),
    CLASSROOM("classroom", R.string.tab_classroom, Icons.Filled.School),
    ASSESSMENT("assessment", R.string.tab_assessment, Icons.Filled.Quiz),
    RELAX("relax", R.string.tab_relax, Icons.Filled.SelfImprovement),
    CENTER("center", R.string.tab_center, Icons.Filled.Person),
}

class MainActivity : ComponentActivity() {
    override fun onStart() {
        super.onStart()
        (application as TongshuApplication).container.band.resume()
    }
    override fun onStop() {
        (application as TongshuApplication).container.band.stop()
        super.onStop()
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as TongshuApplication).container
        setContent {
            androidx.compose.runtime.CompositionLocalProvider(LocalAppContainer provides container) {
                RootView()
            }
        }
    }
}

@Composable
fun RootView() {
    val container = LocalAppContainer.current
    val appearance by container.preferences.appearance.collectAsStateWithLifecycle(
        initialValue = com.rocgrey.sleeptongshu.ui.theme.AppAppearance.FRESH,
    )
    val account by container.accountStore.state.collectAsStateWithLifecycle()
    var openingTarget by rememberSaveable { androidx.compose.runtime.mutableStateOf<String?>(null) }
    var showOpening by rememberSaveable { androidx.compose.runtime.mutableStateOf(true) }
    val dark = androidx.compose.foundation.isSystemInDarkTheme()
    com.rocgrey.sleeptongshu.ui.theme.TongshuTheme(appearance = appearance, darkTheme = dark) {
        if (showOpening) {
            com.rocgrey.sleeptongshu.ui.opening.CanopyOpeningScreen(
                onFinish = { route ->
                    openingTarget = route
                    showOpening = false
                },
            )
        } else if (account !is com.rocgrey.sleeptongshu.core.auth.AccountState.SignedIn) {
            androidx.activity.compose.BackHandler { showOpening = true }
            androidx.compose.foundation.layout.Box(Modifier.safeDrawingPadding().imePadding()) {
                com.rocgrey.sleeptongshu.ui.account.AccountScreen()
            }
        } else {
            RootTabView(initialTabRoute = openingTarget, consumed = { openingTarget = null })
        }
    }
}

/** 根导航 CompositionLocal：次级页面通过它 navigate。 */
val LocalRootNav = androidx.compose.runtime.staticCompositionLocalOf<NavHostController> {
    error("NavHostController 未提供")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RootTabView(initialTabRoute: String? = null, consumed: () -> Unit = {}) {
    val container = LocalAppContainer.current
    val navController = rememberNavController()
    androidx.compose.runtime.LaunchedEffect(initialTabRoute) {
        val target = initialTabRoute ?: return@LaunchedEffect
        if (SleepTab.entries.any { it.route == target }) {
            navController.navigate(target) {
                popUpTo(SleepTab.SLEEP.route) { inclusive = false }
                launchSingleTop = true
            }
            consumed()
        }
    }
    val backStack by navController.currentBackStackEntryAsState()
    val currentRoute = backStack?.destination?.route
    val isMainTab = currentRoute in SleepTab.entries.map { it.route }

    // 启动时恢复会话校验（与 iOS /auth/me 校验一致）
    androidx.compose.runtime.LaunchedEffect(Unit) {
        container.accountStore.restoreValidate()
        container.contentStore.refresh(force = false)
    }

    Scaffold(
        topBar = {
            if (!isMainTab && currentRoute != null) {
                TopAppBar(
                    title = { Text(subPageTitle(currentRoute)) },
                    navigationIcon = {
                        androidx.compose.material3.IconButton(onClick = { navController.popBackStack() }) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                        }
                    },
                )
            }
        },
        bottomBar = {
            if (isMainTab) {
                Surface(color = MaterialTheme.colorScheme.surface) {
                    Row(Modifier.fillMaxWidth().navigationBarsPadding().selectableGroup()) {
                        SleepTab.entries.forEach { tab ->
                            val selected = currentRoute == tab.route
                            Column(
                                modifier = Modifier.weight(1f).selectable(
                                    selected = selected,
                                    role = Role.Tab,
                                    onClick = { navController.openMainTab(tab) },
                                ).heightIn(min = 68.dp).padding(vertical = 6.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                            ) {
                                com.rocgrey.sleeptongshu.ui.opening.CanopyIcon(tab.ordinal, selected = selected)
                                Text(LocalContext.current.getString(tab.labelRes), maxLines = 1,
                                    fontSize = 11.sp, lineHeight = 15.sp,
                                    color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        },
    ) { padding ->
        androidx.compose.runtime.CompositionLocalProvider(LocalRootNav provides navController) {
        NavHost(
            navController = navController,
            startDestination = SleepTab.SLEEP.route,
            modifier = Modifier.padding(padding),
        ) {
            // 与 iOS 0.6.23 一致的五个主 Tab
            composable(SleepTab.SLEEP.route) { SleepDashboardScreen() }
            composable(SleepTab.CLASSROOM.route) { SleepClassroomScreen() }
            composable(SleepTab.ASSESSMENT.route) { com.rocgrey.sleeptongshu.ui.psqi.PSQIScreen() }
            composable(SleepTab.RELAX.route) { com.rocgrey.sleeptongshu.ui.relax.RelaxToolsScreen() }
            composable(SleepTab.CENTER.route) { com.rocgrey.sleeptongshu.ui.center.CenterScreen() }
            // 次级页面（用户中心与各模块自行 navigate）
            composable("account") { com.rocgrey.sleeptongshu.ui.account.AccountScreen() }
            composable("membership") { com.rocgrey.sleeptongshu.ui.center.MembershipScreen() }
            composable("monitoring") { MonitoringScreen() }
            composable("trends") { TrendsScreen() }
            composable("health") { HealthOverviewScreen() }
            composable("breathing") { com.rocgrey.sleeptongshu.ui.classroom.BreathingScreen() }
            composable("noise") { com.rocgrey.sleeptongshu.ui.classroom.WhiteNoiseScreen() }
            composable("goodnight") { com.rocgrey.sleeptongshu.ui.classroom.GoodnightScreen() }
            composable("products") { com.rocgrey.sleeptongshu.ui.relax.ProductsScreen() }
            composable("classroom/article/{itemId}") { entry ->
                com.rocgrey.sleeptongshu.ui.classroom.ClassroomDetailScreen(
                    itemId = entry.arguments?.getString("itemId") ?: "",
                )
            }
            composable("classroom/video/{itemId}") { entry ->
                com.rocgrey.sleeptongshu.ui.classroom.ClassroomVideoScreen(
                    itemId = entry.arguments?.getString("itemId") ?: "",
                )
            }
            composable("health/metric/{metricId}") { entry ->
                com.rocgrey.sleeptongshu.ui.health.HealthMetricDetailScreen(
                    metricId = entry.arguments?.getString("metricId") ?: "",
                )
            }
        }
        }
    }
}

private fun subPageTitle(route: String): String = when {
    route == "account" -> "我的账号"
    route == "membership" -> "睡眠会员"
    route == "monitoring" -> "监测与设备"
    route == "trends" -> "趋势"
    route == "health" -> "身体状态"
    route == "breathing" -> "4-7-8 呼吸"
    route == "noise" -> "音乐与白噪音"
    route == "goodnight" -> "晚安"
    route == "products" -> "掌心安睡仪"
    route.startsWith("classroom/article") -> "睡眠学堂"
    route.startsWith("classroom/video") -> "课程播放"
    route.startsWith("health/metric") -> "指标详情"
    else -> "晚上好"
}

// The sleep destination is the permanent root. Restoring state for the root can
// reinstate the child just popped (e.g. classroom) rather than showing sleep.
private fun NavHostController.openMainTab(tab: SleepTab) {
    if (currentDestination?.route == tab.route) return
    if (tab == SleepTab.SLEEP) {
        popBackStack(SleepTab.SLEEP.route, inclusive = false, saveState = true)
        if (currentDestination?.route != SleepTab.SLEEP.route) {
            navigate(SleepTab.SLEEP.route) {
                popUpTo(graph.id) { inclusive = false }
                launchSingleTop = true
                restoreState = false
            }
        }
        return
    }
    navigate(tab.route) {
        popUpTo(SleepTab.SLEEP.route) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}
