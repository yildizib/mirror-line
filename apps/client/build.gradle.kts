plugins {
    kotlin("multiplatform")
    id("com.android.kotlin.multiplatform.library")
    id("org.jetbrains.compose")
    id("org.jetbrains.kotlin.plugin.compose")
}

kotlin {
    jvmToolchain(21)
    android {
        namespace = "io.github.yildizib.mirrorline.client"
        compileSdk = 37
        minSdk = 26
        androidResources.enable = true
    }
    jvm("desktop")
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework { baseName = "MirrorLineClient" }
    }

    sourceSets {
        commonMain.dependencies {
            implementation(project(":apps:pairing-core"))
            implementation("org.jetbrains.compose.foundation:foundation:1.12.2")
            implementation("org.jetbrains.compose.material3:material3:1.9.0")
            implementation(compose.components.resources)
            implementation("androidx.navigationevent:navigationevent-compose:1.1.1")
            implementation("org.jetbrains.androidx.lifecycle:lifecycle-runtime-compose:2.11.0")
            implementation("org.jetbrains.androidx.lifecycle:lifecycle-viewmodel-compose:2.11.0")
        }
        named("desktopMain") {
            dependencies {
                implementation(compose.desktop.currentOs)
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-swing:1.11.0")
            }
        }
        named("desktopTest") {
            dependencies {
                implementation(kotlin("test-junit"))
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
            }
        }
    }
}

// Desktop test classpath only: the project's coroutines alignment resolves kotlinx-coroutines-test to 1.11.0,
// which is not in the offline Gradle cache. 1.9.0 is the cached release used for these evidence tests.
configurations.matching { it.name.startsWith("desktopTest") }.configureEach {
    resolutionStrategy.force(
        "org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0",
        "org.jetbrains.kotlinx:kotlinx-coroutines-test-jvm:1.9.0",
    )
}

compose.resources {
    packageOfResClass = "io.github.yildizib.mirrorline.client.resources"
}

compose.desktop {
    application { mainClass = "io.github.yildizib.mirrorline.client.DesktopMainKt" }
}
