# Phase 14 — Paired Android emulator smoke

Issue: [#323](https://github.com/yildizib/mirror-line/issues/323).
Requires the [Phase 13 Compose stack](../F-322-local-qa-environment/plan.md).

| Check | Local acceptance |
| --- | --- |
| A1 | Verify the real Android Primary signs in to the local server. Confirm matching verification codes and complete Source pairing using the app UI. |
| A2 | Grant status sharing, queue an encrypted simulated 19% battery observation, and verify the Primary shows it after commit and ACK. |
| A3 | Verify exactly one acknowledged encrypted status row in PostgreSQL. Shut down the Compose project and verify resource removal. |
| A4 | Run the exact candidate gate, retaining artifact hashes and smoke output. |

Use two disposable, clean API 37 emulators with English locale and Pixel 8
resolution. The runner checks each emulator identity and refuses to install
over an existing MirrorLine application. For a repeat run, recreate the
disposable emulators or uninstall the fixture APK from those emulators.

```sh
./gradlew :apps:server:bootJar :apps:android:assembleDebug
tools/qa/run-local-stack \
  --jar apps/server/build/libs/server.jar \
  --paired-apk apps/android/build/outputs/apk/debug/android-debug.apk \
  --source emulator-5564 MirrorLineQaSource \
  --primary emulator-5566 MirrorLineQaPrimary
```

The runner uses the default emulator HTTP port for the account and pairing
client and installs only the generated public certificate for the debug TLS
delivery path. The runner generates a fresh synthetic account for Android.
The battery value is simulated. Carrier, physical battery, OEM behavior,
and live providers remain part of grouped external validation.
