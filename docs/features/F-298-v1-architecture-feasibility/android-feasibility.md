# Android lifecycle feasibility

This is the K3 protocol for [V1-298](plan.md). Execution is scheduled for
[Phase 11](../../tasks.md#phase-11) after all in-scope Android V1 screens
are complete. Use two physical Android devices as Source and Primary.
Use synthetic payloads, isolated test
accounts where needed, and independent networks for network-change cases.
Record OS and vendor, app candidate, power/permission settings, timestamps,
observed transitions, and limitations. Do not store message content or
credentials in evidence.

| Scenario | Expected observation | Result |
| --- | --- | --- |
| App foreground on each role | Allowed test activity occurs; disabled permission prevents capture | Unverified |
| Screen off and Doze | Record whether permitted Source events and Primary sync signals survive, plus latency or loss | Unverified |
| OS process reclaim and fresh launch | Resume authorized processing from durable state without processing the same event twice | Unverified |
| User force-stop | Record that delivery is suspended or restricted; verify recovery after manual re-open without assuming background delivery | Unverified |
| Network loss and recovery | Show last known state; resume authorized sync; no late replay of an offline action | Unverified |
| Permission withdrawal and revocation | Stop affected capture or execution; previously committed records remain consistent | Unverified |
| OEM battery restriction | Compare behavior with the default setting; record unsupported combinations | Unverified |

The protocol does not grant permissions, configure production push, or
claim parity. Where a product transport is not yet implemented, use a
minimal synthetic probe and label its evidence as feasibility only.

## Launcher lifecycle probe

Run on a dedicated test device without an existing MirrorLine installation.
Use the debug APK from the candidate's verified build. Record the candidate,
API level, and process presence before and after each step.

```sh
adb devices -l
ANDROID_TEST_SERIAL='replace-with-test-device-serial'
adb -s "$ANDROID_TEST_SERIAL" install apps/android/build/outputs/apk/debug/android-debug.apk
adb -s "$ANDROID_TEST_SERIAL" shell am start -W -n io.github.yildizib.mirrorline/.MainActivity
adb -s "$ANDROID_TEST_SERIAL" shell pidof io.github.yildizib.mirrorline
adb -s "$ANDROID_TEST_SERIAL" shell am force-stop io.github.yildizib.mirrorline
adb -s "$ANDROID_TEST_SERIAL" shell pidof io.github.yildizib.mirrorline
adb -s "$ANDROID_TEST_SERIAL" shell am start -W -n io.github.yildizib.mirrorline/.MainActivity
```

The process should be present after launch, absent after force-stop, and
present after manually reopening. This probe does not measure event capture,
push delivery, or recovery of durable sync state. Those scenarios need
their own synthetic probes. Remove the test APK after evidence is saved.
