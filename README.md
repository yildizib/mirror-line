# MirrorLine V1

MirrorLine is being rebuilt with Kotlin Multiplatform and a Kotlin Spring Boot
server. See the [roadmap](docs/plan.md) and [quality profile](docs/quality-profile.md).
This baseline has no account, pairing, or sync behavior.

## Local bootstrap

Use Java 21 and an Android SDK with API 37 installed. Run from the repository root:

```sh
./gradlew :apps:android:assembleDebug
./gradlew :apps:server:test :apps:server:bootJar
```

The Android entry point displays the shared Compose screen. iOS and desktop
targets are dormant during Android-first work. Run the server locally with
`./gradlew :apps:server:bootRun`.
