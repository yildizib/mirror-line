# Phase 21 — Local backend health and diagnostics

Issue: [#333](https://github.com/yildizib/mirror-line/issues/333).

- `/actuator/health/liveness` reports application liveness while PostgreSQL
  is unavailable. `/actuator/health/readiness` reflects whether the
  application and database are ready to serve requests.
- Responses expose only `status`. Other Actuator endpoints are not
  exposed. Fixture secrets must remain out of the server logs.
- Run the [local stack](../F-322-local-qa-environment/plan.md) with
  `--health-probes` to verify both endpoints before, during, and after the
  local database interruption.
- Retain the exact candidate gate and local Compose observations. Reverse
  proxy, alert routing and monitoring for the target host are Phase 24.
