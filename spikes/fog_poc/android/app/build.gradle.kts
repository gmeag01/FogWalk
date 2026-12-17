import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val naverMapClientId: String = run {
    val candidates = listOf(
        rootProject.file("local.properties"),
        rootProject.file("../../../app/android/local.properties"),
    )
    var found = ""
    for (file in candidates) {
        if (file.exists()) {
            val props = Properties()
            file.inputStream().use { props.load(it) }
            val value = props.getProperty("NAVER_MAP_CLIENT_ID")?.trim() ?: ""
            if (value.isNotEmpty()) {
                found = value
                break
            }
        }
    }
    found
}

val teamKeystore = rootProject.file("../../../app/android/keystore/debug-team.jks")

android {
    namespace = "kr.fogexplorer.fog_poc"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "kr.fogexplorer.app.demo"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["NAVER_MAP_CLIENT_ID"] = naverMapClientId
    }

    if (teamKeystore.exists()) {
        signingConfigs {
            getByName("debug") {
                storeFile = teamKeystore
                storePassword = "fogwalk-debug"
                keyAlias = "fogwalk-debug"
                keyPassword = "fogwalk-debug"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
