# MirrorLine V1

MirrorLine is being rebuilt with Kotlin Multiplatform and a Kotlin Spring Boot
server. See the [roadmap](docs/plan.md) and [quality profile](docs/quality-profile.md).
This baseline has no account, pairing, or sync behavior.

## Local bootstrap

Use Java 21 and an Android SDK with API 37 installed. Run from the repository root:

```sh
./gradlew :apps:android:assembleDebug
./gradlew :apps:client:run
./gradlew :apps:server:test :apps:server:bootJar
```

The Android and desktop entry points display the same shared Compose screen.
The client declares iOS device and simulator framework targets; the iOS app
entry point is scheduled for Phase 9. Run the server locally with
`./gradlew :apps:server:bootRun`.
