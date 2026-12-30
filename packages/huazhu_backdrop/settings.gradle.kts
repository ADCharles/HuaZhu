pluginManagement {
    plugins {
        kotlin("multiplatform") version "2.4.21"
        id("org.jetbrains.kotlin.plugin.compose") version "2.4.21"
        id("com.android.kotlin.multiplatform.library") version "9.2.1"
    }
    repositories {
        mavenCentral()
        google()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositories {
        mavenCentral()
        google()
    }
}
rootProject.name = "HuaZhuBackdrop"
