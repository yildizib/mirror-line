plugins {
    id("com.android.application") version "9.2.1" apply false
    id("com.android.kotlin.multiplatform.library") version "9.2.1" apply false
    kotlin("multiplatform") version "2.4.20" apply false
    kotlin("jvm") version "2.4.20" apply false
    kotlin("plugin.jpa") version "2.4.20" apply false
    kotlin("plugin.spring") version "2.4.20" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false
    id("org.jetbrains.compose") version "1.12.2" apply false
    id("org.springframework.boot") version "4.1.3" apply false
    id("dev.detekt") version "2.0.0-alpha.8"
    id("org.jetbrains.kotlinx.kover") version "0.9.11" apply false
}

val ktlint by configurations.creating {
    attributes {
        attribute(Bundling.BUNDLING_ATTRIBUTE, objects.named(Bundling.SHADOWED))
    }
}

dependencies {
    ktlint("com.pinterest.ktlint:ktlint-cli:1.8.0")
}

val kotlinSources = fileTree("apps") { include("**/src/**/*.kt") }
val buildScripts =
    files("settings.gradle.kts", "build.gradle.kts") +
        fileTree("apps") { include("**/build.gradle.kts") }

tasks.register<JavaExec>("ktlintCheck") {
    group = "verification"
    description = "Check formatting of Kotlin sources and Gradle Kotlin scripts."
    classpath = ktlint
    mainClass.set("com.pinterest.ktlint.Main")
    args((kotlinSources + buildScripts).files.sorted().map { it.relativeTo(rootDir).path })
}

detekt {
    source.setFrom(kotlinSources)
    buildUponDefaultConfig = true
    config.setFrom("config/detekt.yml")
}
