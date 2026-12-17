import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val localProperties = Properties().apply {
    val localPropertiesFile = rootProject.file("local.properties")
    if (localPropertiesFile.exists()) {
        localPropertiesFile.inputStream().use { load(it) }
    }
}
val naverMapClientId: String = localProperties.getProperty("NAVER_MAP_CLIENT_ID") ?: ""

android {
    namespace = "kr.fogexplorer.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "kr.fogexplorer.app"
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["NAVER_MAP_CLIENT_ID"] = naverMapClientId
    }

    signingConfigs {
        getByName("debug") {
            storeFile = file("../keystore/debug-team.jks")
            storePassword = "fogwalk-debug"
            keyAlias = "fogwalk-debug"
            keyPassword = "fogwalk-debug"
        }
    }

    flavorDimensions += "env"
    productFlavors {
        create("prod") {
            dimension = "env"
        }
        create("demo") {
            dimension = "env"
            applicationIdSuffix = ".demo"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-location:21.3.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
