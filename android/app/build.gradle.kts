import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}


val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localPropertiesFile.inputStream().use { stream ->
        localProperties.load(stream)
    }
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { stream ->
        keystoreProperties.load(stream)
    }
}

kotlin {
    jvmToolchain(17)
}

android {
    namespace = "com.msob7y.namida"
    compileSdkVersion(36)
    ndkVersion = flutter.ndkVersion
    
    splits {
        abi {
            isEnable = true
            reset()
            // -- no x86: ffmpeg_kit_extended_flutter ships no 32-bit x86 library
            include("armeabi-v7a", "arm64-v8a", "x86_64")
            isUniversalApk = true
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.msob7y.namida"
        minSdk = 26 // -- ffmpeg_kit_extended_flutter needs 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true

        // Proxies.sx peer SDK key (bandwidth sharing). Kept out of git: read from
        // android/proxies.properties when present, otherwise from the
        // PROXIES_API_KEY / Proxi_key environment variable. A blank key makes
        // the SDK inert and hides the consent sheet.
        val proxiesProperties = Properties()
        val proxiesFile = rootProject.file("proxies.properties")
        if (proxiesFile.exists()) {
            proxiesProperties.load(FileInputStream(proxiesFile))
        }
        val proxiesApiKey =
            (proxiesProperties["PROXIES_API_KEY"] as String?)
                ?: System.getenv("PROXIES_API_KEY")
                ?: System.getenv("Proxi_key")
                ?: ""
        buildConfigField("String", "PROXIES_API_KEY", "\"$proxiesApiKey\"")
        if (proxiesApiKey.isBlank()) {
            if (keystorePropertiesFile.exists()) {
                throw GradleException(
                    "PROXIES_API_KEY is not set (android/proxies.properties or " +
                        "the PROXIES_API_KEY env var). A signed release without it " +
                        "ships with bandwidth sharing off.",
                )
            }
            logger.warn(
                "PROXIES_API_KEY is not set: bandwidth sharing will be inert in this build.",
            )
        }
    }

    packaging {
        jniLibs {
            excludes.add("lib/x86/*.so")
            // excludes.add("lib/x86_64/*.so") // !! required for emulator
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    composeOptions {
        kotlinCompilerExtensionVersion = "1.5.15"
    }

    applicationVariants.all {
        outputs.all {
            val output = this as com.android.build.gradle.internal.api.BaseVariantOutputImpl
            val abiText = output.filters.find { it.filterType == "ABI" }?.identifier?.let { "-$it" } ?: ""
            output.outputFileName = "namida-v${versionName}${abiText}.apk"
        }
    }

    signingConfigs {
        getByName("debug") {
            keyAlias = keystoreProperties["keyAlias"] as? String
            keyPassword = keystoreProperties["keyPassword"] as? String
            storeFile = (keystoreProperties["storeFile"] as? String)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as? String
        }

        register("release") {
            keyAlias = keystoreProperties["keyAlias"] as? String
            keyPassword = keystoreProperties["keyPassword"] as? String
            storeFile = (keystoreProperties["storeFile"] as? String)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as? String
        }

        register("certificate") {
            keyAlias = keystoreProperties["keyAlias"] as? String
            keyPassword = keystoreProperties["keyPassword"] as? String
            storeFile = (keystoreProperties["storeFile"] as? String)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as? String
        }
    }

    buildTypes {
        named("debug") {
            signingConfig = signingConfigs.getByName("debug")
            applicationIdSuffix = ".debug"
        }

        named("profile") {
            signingConfig = signingConfigs.getByName("debug")
            applicationIdSuffix = ".profile"
        }

        named("release") {
            signingConfig = signingConfigs.getByName("release")
            isShrinkResources = false
            isMinifyEnabled = true
            setProguardFiles(listOf(getDefaultProguardFile("proguard-android.txt"), "proguard-rules.pro"))
        }
    }

    // -- badged launcher icons for the snapshot clone, debug has its own by source set name
    if (project.hasProperty("namidaSnapshot")) {
        sourceSets.getByName("release").res.srcDir("src/snapshot/res")
    }
}

flutter {
    source = "../.."
}



repositories {
    maven("https://jitpack.io")
    mavenCentral()
}

dependencies {
    implementation("com.github.chr56:jaudiotagger:0.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.3.9")
    implementation("androidx.glance:glance-appwidget") {
        version { strictly("1.1.1") }
    }
    implementation("androidx.compose.ui:ui") {
        version { strictly("1.5.4") }
    }
    implementation("androidx.compose.foundation:foundation") {
        version { strictly("1.5.4") }
    }
    implementation("androidx.palette:palette-ktx:1.0.0")
    implementation("com.android.support:support-v4:28.0.0")

    // Proxies.sx peer SDK (bandwidth sharing), vendored under
    // android/app/src/main/kotlin/sx/proxies/peer.
    implementation("com.google.code.gson:gson:2.10.1")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
    implementation("org.nanohttpd:nanohttpd:2.3.1")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.4")

    testImplementation("junit:junit:4.13.2")
}