import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins {
    kotlin("multiplatform")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.android.kotlin.multiplatform.library")
}

kotlin {
    android {
        namespace = "com.huazhu.backdrop"
        compileSdk { version = release(37) { minorApiLevel = 2 } }
        minSdk = 24
    }
    val framework = XCFramework("HuaZhuBackdrop")
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "HuaZhuBackdrop"
            isStatic = true
            framework.add(this)
        }
    }
    applyDefaultHierarchyTemplate()
    sourceSets {
        androidMain.dependencies {
            implementation("androidx.savedstate:savedstate:1.4.0")
        }
        commonMain.dependencies {
            implementation("io.github.kyant0:backdrop:2.0.2")
            implementation("io.github.kyant0:shapes:1.2.1")
            implementation("org.jetbrains.compose.foundation:foundation:1.13.0")
            implementation("org.jetbrains.compose.ui:ui:1.13.0")
        }
        iosMain { kotlin.srcDir("src/skikoMain/kotlin") }
    }
}
