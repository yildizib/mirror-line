# Phase 19 — Android lifecycle recovery

Issue: [#330](https://github.com/yildizib/mirror-line/issues/330).

Run the [paired emulator procedure](../F-323-paired-emulator-smoke/plan.md)
with `--android-lifecycle`. The runner force-stops and reopens the Primary,
then reboots both disposable emulators and verifies that their boot
counters advanced. The existing account and paired status must reopen
without re-pairing. Re-enter Source sharing; a new simulated observation
must reach the Primary and both observations must have a durable ACK.

This checks restart and the documented Source route re-entry on API 37.
The Phase 8 background reconnect evidence remains applicable. Physical
OEM lifecycle, real battery measurements and Doze are Phase 24.
