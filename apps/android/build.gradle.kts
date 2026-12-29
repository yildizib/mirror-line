plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "io.github.yildizib.mirrorline"
    compileSdk = 37

    defaultConfig {
        applicationId = "io.github.yildizib.mirrorline"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    sourceSets {
        getByName("androidTest") {
            // Shared API contract files, read by the adapter tests as assets.
            assets.directories.add("../../contracts")
        }
    }
}

dependencies {
    implementation(project(":apps:client"))
    implementation(project(":apps:pairing-core"))
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("org.jetbrains.compose.material3:material3:1.9.0")
    implementation("com.google.zxing:core:3.5.4")
    implementation("org.bouncycastle:bcprov-jdk18on:1.84")
    androidTestImplementation("androidx.compose.ui:ui-test-junit4:1.12.1")
    // API 37 removed InputManager.getInstance(), which Espresso 3.7 still calls.
    androidTestImplementation("androidx.test.espresso:espresso-core:3.8.0-alpha04")
    androidTestImplementation("androidx.test:runner:1.8.0-alpha04")
}
