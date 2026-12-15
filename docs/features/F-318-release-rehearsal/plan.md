# Phase 12 — Local Android release rehearsal

Issue: [#318](https://github.com/yildizib/mirror-line/issues/318).

Freeze the commit and target base in the `tools/qa/verify` manifest and run
the gate from a clean detached checkout. Record SHA-256 digests for the
debug APK, the instrumentation APK, the server JAR, and the prior artifacts
used for rollback.

| Check | Local rehearsal |
| --- | --- |
| R1 Exact candidate | Run the required quality, coverage, JVM test, and build gates. |
| R2 Android install and rollback | Fresh-install the candidate on a disposable API 37 emulator. Install the Phase 8 APK on clean state, then replace it in place with the candidate, force-stop and reopen, and replace it with the Phase 8 APK. Verify the launch activity, signing-key usability, and preservation of the encrypted pairing seed across the three transitions. |
| R3 Server recovery | Run the [Phase 11 recovery procedure](../F-317-local-hardening/plan.md#recovery-rehearsal) with the exact candidate and Phase 8 JARs. |
| R4 Evidence and handoff | Record the candidate, commands, artifact digests, results, and limits on the issue and PR. Keep the [external validation group](../../tasks.md#final-external-validation) open for its target-environment evidence. |

Phase 8 is the rollback baseline so the Android replacement crosses the
Phase 11 client change. The debug APKs use the same `versionCode`; the test
exercises replacement in place. Signed release downgrade compatibility
remains unverified. The server versions use the same database schema.

Local rehearsal does not supply physical-device, carrier, live provider,
or target VPS evidence. Release signing, deployment, and publication
require separate authorization.
