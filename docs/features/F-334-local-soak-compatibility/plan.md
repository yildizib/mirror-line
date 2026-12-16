# Phase 22 — Local soak and Android compatibility

Issue: [#334](https://github.com/yildizib/mirror-line/issues/334).

Run the local Compose stack for at least five minutes. The runner records backend
readiness, persisted synthetic account counts, and container CPU and
memory observations approximately once a minute in a new JSONL evidence
file, including an observation at the end. Require successful samples
throughout, a stable account count, and removal of the disposable Compose
containers, networks, and volumes.

```sh
QA_HTTP_PORT=18081 QA_HTTPS_PORT=18444 \
  tools/qa/run-local-stack --jar apps/server/build/libs/server.jar \
  --soak-seconds 300 --soak-evidence /path/to/new/soak.jsonl
```

Run the [paired emulator smoke](../F-323-paired-emulator-smoke/plan.md) on
API 35 and API 37 using the candidate APK and record each result. These are
representative emulators, not proof of the entire advertised SDK range or
physical OEM, carrier, and battery behavior.

The five-minute run verifies the local sampling and teardown workflow.
The 24-hour soak remains a separate [Phase 24 target-host acceptance
check](../../tasks.md#final-external-validation), using the authorized
deployment and isolated synthetic data. Local samples do not count toward
that duration.
