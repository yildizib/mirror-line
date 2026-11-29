# Health, operational metrics and logs

## Health and readiness

Caddy exposes the API and three status-only health paths:
`/actuator/health`, `/actuator/health/liveness`, and
`/actuator/health/readiness`. The readiness group includes the database and
application readiness state. A database outage must fail readiness without
making the process fail liveness. FCM and SMTP delivery are not verified by
readiness; monitor their outcomes separately. A successful readiness check
also does not establish that a specific device received a wake signal.

Use a TLS-valid external probe for readiness at least once per minute. Alert
after three consecutive failures or if the probe itself stops reporting.
Check the isolated database and service logs before restarting anything.

## Private maintenance metrics

The two available operational metrics are readable only by loopback requests
inside the server container. Caddy does not proxy them and neither the server
nor database port is published on the host. Ordinary account credentials do
not grant access. An authorized Docker operator can collect them using:

```sh
docker compose -f infra/vps/compose.yml exec -T server wget -qO- \
  'http://127.0.0.1:8080/actuator/metrics/mirrorline.maintenance.runs?tag=job:mailbox_retention&tag=result:failure'
docker compose -f infra/vps/compose.yml exec -T server wget -qO- \
  'http://127.0.0.1:8080/actuator/metrics/mirrorline.maintenance.last_success_epoch_seconds?tag=job:mailbox_retention'
```

Use the deployment's standard Compose configuration and environment. Keep the
collector on the trusted host or run it through an approved operator
environment; do not provide it with public Docker socket access or publish a
metrics port. Store timestamped numeric observations in your existing
monitoring system. Each query must specify the job; counter queries must also
specify the result. Counters reset when the server restarts. The freshness
gauge is UTC epoch seconds, or zero until the first successful completion
since startup; a failed attempt does not update it.

The fixed job codes and initial alert thresholds are:

| Job | Expected cadence | Initial alert |
|---|---|---|
| `mailbox_retention`, `relay_replay_retention`, `push_retention` | 60 seconds | No success within 5 minutes or repeated failures |
| `pairing_expiry`, `pairing_idempotency`, `pairing_create_idempotency`, `device_revoke_idempotency` | 60 seconds | No success within 5 minutes or repeated failures |
| `security_retention`, `key_overlap_scan` | 60 seconds | No success within 5 minutes or repeated failures |
| `key_overlap` | When pending accounts exist | Growth in failure count |
| `push_wake` | 5-second delay between scans | No successful scan within 5 minutes or repeated failures |
| `push_delivery` | When wake jobs are due | Sustained retry growth with few successes |

Allow a startup grace period and adjust for configured scheduler delays and
observed job duration. Per-item jobs may legitimately be idle. Retention
success means the bounded cleanup ran; it does not measure the entire
remaining backlog. Escalate sustained failures, disk pressure or growing
backlogs using the [incident runbooks](INCIDENTS.md). Independently alert
when backup or off-site verification is overdue as described in
[recovery](RECOVERY.md).

## Structured application logs

Application failure messages have fixed fields:

- `code=MAINTENANCE_JOB_FAILED job=<fixed code> result=failure`
- `code=API_REQUEST_FAILED status=<HTTP status> correlation_id=<UUID>`

Aggregate by code, result and job; use the correlation identifier to match a
specific API error, never as a metric label. Do not log or collect passwords,
tokens, device keys, pairing secrets, mail messages, payloads, SQL arguments,
raw request URLs, IP addresses or provider exception bodies. Caddy access
logging and request/body/SQL debug logging are intentionally disabled by
default. Keep server and proxy framework logging at normal production levels.
Framework startup and dependency logs are not guaranteed to be redacted;
restrict log access and sanitize excerpts before publishing them.

Use bounded local container logs and restricted centralized retention (initial
target: 14 days for operational logs). Only authorized operators may access
logs. Operational log retention is independent of the append-only security
audit history. Do not delete audit records to troubleshoot a dependency
failure. Alert on sustained growth in `API_REQUEST_FAILED`; use a controlled
test account or mailbox when confirming SMTP recovery, and a controlled device
for FCM recovery.
