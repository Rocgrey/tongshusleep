plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("com.google.devtools.ksp")
}

val syncSleepAudio by tasks.registering(Sync::class) {
    from("../../sleeptongshu") { include("SleepAudio/*.m4a", "SleepAudioCatalog.json") }
    into(layout.buildDirectory.dir("generated/sleepLibrary"))
}
android {
    sourceSets["main"].assets.srcDir(layout.buildDirectory.dir("generated/sleepLibrary"))
    tasks.named("preBuild").configure { dependsOn(syncSleepAudio) }
    androidResources { noCompress += "m4a" }
    namespace = "com.rocgrey.sleeptongshu"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.rocgrey.sleeptongshu"
        minSdk = 26
        targetSdk = 35
        versionCode = 31
        versionName = "0.6.36.2"

        // 与 iOS Configuration/Service.xcconfig 同口径：
        // 只放 API 前缀；网关 sharecode 按仓库约定不提交，见 README。
        buildConfigField("String", "SLEEP_API_BASE_URL", "\"https://sleep.tongshugene.net:8443/api/v1\"")
        buildConfigField("String", "SLEEP_GATEWAY_SHARE_CODE", "\"\"")
        buildConfigField("boolean", "SLEEP_RECOVERY_ENABLED", "true")
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // 低版本系统(API 26+)兼容 java.time 全部 API，防止 NoSuchMethodError 闪退
        isCoreLibraryDesugaringEnabled = true
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    debugImplementation("androidx.compose.ui:ui-tooling")

    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.navigation:navigation-compose:2.8.5")
    implementation("androidx.datastore:datastore-preferences:1.1.1")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")

    // 网络：与后端 FastAPI 契约对齐
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.squareup.retrofit2:retrofit:2.11.0")
    implementation("com.jakewharton.retrofit:retrofit2-kotlinx-serialization-converter:1.0.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")

    // 本地存储：睡眠记录与课程进度
    implementation("androidx.room:room-runtime:2.6.1")
    implementation("androidx.room:room-ktx:2.6.1")
    ksp("androidx.room:room-compiler:2.6.1")

    // 视频播放（睡眠课堂课程）
    implementation("androidx.media3:media3-exoplayer:1.5.1")
    implementation("androidx.media3:media3-ui:1.5.1")

    // 系统健康（对应 iOS HealthKit）
    implementation("androidx.health.connect:connect-client:1.1.0-alpha11")

    // 提醒与后台
    implementation("androidx.work:work-runtime-ktx:2.10.0")

    // Iwown BLE SDK（BIO-7349 手环）
    implementation(files("libs/blesdk260618.aar"))
    implementation(files("libs/libble-0.5.aar"))
    implementation("com.google.protobuf:protobuf-java:3.11.0")
    implementation("io.reactivex.rxjava2:rxjava:2.2.3")
    implementation("io.reactivex.rxjava2:rxandroid:2.1.0")
    implementation("com.alibaba:fastjson:1.2.83")
    implementation("androidx.localbroadcastmanager:localbroadcastmanager:1.0.0")

    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
}
