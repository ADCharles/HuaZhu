import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val buildDefines = (project.findProperty("dart-defines") as? String).orEmpty()
    .split(',').filter { it.isNotBlank() }.map {
        String(Base64.getDecoder().decode(it), Charsets.UTF_8)
    }.associate { val parts = it.split('=', limit = 2); parts[0] to parts.getOrElse(1) { "" } }
val edition = buildDefines["ECJTU_EDITION"] ?: "dev"
val testRevision = buildDefines["ECJTU_TEST_REVISION"] ?: "1"

require(edition in setOf("dev", "test", "pro"))
val bundleSourceHan = when (buildDefines["ECJTU_BUNDLE_SOURCE_HAN"]) {
    "true" -> true
    null, "false" -> false
    else -> throw GradleException("ECJTU_BUNDLE_SOURCE_HAN must be true or false.")
}

run {
    val sdk = Properties().apply {
        rootProject.file("local.properties").inputStream().use { load(it) }
    }.getProperty("flutter.sdk")
    val dart = file("$sdk/bin/cache/dart-sdk/bin").resolve(
        if (System.getProperty("os.name").startsWith("Windows")) "dart.exe" else "dart"
    )
    val filter = rootProject.file("../tools/releases/prepare_android_assets.dart")
    val indexer = rootProject.file("../tools/physics/index_vectors.dart")
    val physics = rootProject.file("../lib/features/physics")
    val calendar = rootProject.file("../lib/data/demo_accounts.dart")
    tasks.withType<Copy>().configureEach {
        val release = name.endsWith("Release")
        if (name.startsWith("copyFlutterAssets") && (release || !bundleSourceHan)) {
            inputs.files(filter, indexer)
            inputs.property("bundleSourceHan", bundleSourceHan)
            inputs.files(physics.resolve("physics_formula_assets.dart"))
            if (!bundleSourceHan) {
                exclude("**/assets/fonts/SourceHanSansCN-*.otf", "**/assets/licenses/SourceHanSansCN-OFL.txt")
                inputs.dir(physics)
                inputs.file(calendar)
            }
            doLast {
                val assets = destinationDir.resolve("flutter_assets")
                val process = ProcessBuilder(
                    dart.path, filter.path, assets.path, bundleSourceHan.toString(), release.toString()
                ).inheritIO().start()
                check(process.waitFor() == 0) { "Flutter asset preparation failed." }
            }
        }
    }
}

android {
    namespace = "org.huazhu.huazhu"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    ndkVersion = flutter.ndkVersion
    buildFeatures { resValues = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.huazhu.community.$edition"
        resValue("string", "app_name", when (edition) {
            "test" -> "华助·公开测试版"
            "pro" -> "华助·公开版"
            else -> "华助·公开开发版"
        })
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        val target = project.findProperty("target-platform")
        if (target == "android-x64" || target == "android-arm64") {
            ndk {
                abiFilters.clear()
                abiFilters.add(if (target == "android-x64") "x86_64" else "arm64-v8a")
            }
        }
        versionCode = flutter.versionCode
        versionName = if (edition == "test") "${flutter.versionName} test v$testRevision" else flutter.versionName
    }

    if (providers.environmentVariable("ECJTU_COMPRESS_NATIVE_LIBS").orNull == "true") {
        packaging.jniLibs.useLegacyPackaging = true
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            if (edition == "pro") {
                isMinifyEnabled = true
                isShrinkResources = true
                proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            }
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

dependencies {
    implementation("com.huazhu:backdrop:1.0")
}
