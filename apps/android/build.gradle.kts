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
    }
}

dependencies {
    implementation(project(":apps:client"))
    implementation("androidx.activity:activity-compose:1.13.0")
}
