plugins {
    kotlin("jvm")
    kotlin("plugin.jpa")
    kotlin("plugin.spring")
    id("org.springframework.boot")
    id("org.jetbrains.kotlinx.kover")
}

kotlin {
    jvmToolchain(21)
}

dependencies {
    implementation(platform("org.springframework.boot:spring-boot-dependencies:4.1.3"))
    implementation(project(":apps:server:account-core"))
    implementation(project(":apps:pairing-core"))
    implementation("org.springframework.boot:spring-boot-starter-web")
    implementation("org.springframework.boot:spring-boot-starter-data-jpa") {
        // EPL-2.0 only, so it cannot ship with AGPL code; the server uses no AspectJ aspects.
        exclude(group = "org.aspectj", module = "aspectjweaver")
    }
    implementation("org.springframework.boot:spring-boot-starter-liquibase")
    implementation("org.liquibase:liquibase-core") {
        because("Liquibase 5 uses FSL-1.1-ALv2, which is not open source; 4.33.0 is Apache 2.0")
        version { strictly("4.33.0") }
    }
    implementation("org.springframework.boot:spring-boot-starter-mail")
    implementation("org.springframework.boot:spring-boot-starter-actuator")
    implementation("org.springframework.security:spring-security-crypto")
    implementation("tools.jackson.module:jackson-module-kotlin")
    implementation("com.github.f4b6a3:uuid-creator:6.1.1")
    implementation(kotlin("reflect"))
    runtimeOnly("org.bouncycastle:bcprov-jdk18on:1.84")
    runtimeOnly("org.postgresql:postgresql")

    testImplementation("org.springframework.boot:spring-boot-starter-test")
    testImplementation("com.tngtech.archunit:archunit-junit5:1.5.1")
    testImplementation("com.icegreen:greenmail:2.1.7")
    testImplementation("org.testcontainers:testcontainers-junit-jupiter")
    testImplementation("org.testcontainers:testcontainers-postgresql")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.test {
    useJUnitPlatform()
}

kover {
    reports {
        verify {
            rule("Server JVM overall line coverage") {
                minBound(80)
            }
        }
    }
}
