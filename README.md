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

## License

Copyright (C) 2026 İbrahim YILDIZ

MirrorLine is free software under the [GNU Affero General Public License](LICENSE),
version 3 or, at your option, any later version (`AGPL-3.0-or-later`). It comes
without any warranty. Releases up to v0.4.0 were published under Apache 2.0 and
keep that license. Libraries keep their own licenses; see the
[third-party notices](THIRD_PARTY_NOTICES.md).
