# Operations incident runbooks

## Common response

Assign an incident lead, record UTC start time, symptoms, scope and changes.
Check service health and recent deployment/configuration changes using
`docker compose -f infra/vps/compose.yml ps` and bounded service logs, e.g.
`docker compose -f infra/vps/compose.yml logs --since 15m --tail 200 server`.
Run Compose commands with the deployment's normal environment/configuration.
Keep credentials, tokens, message contents and personal data out of tickets and
logs. Communicate impact and updates; preserve evidence and avoid mass restarts,
volume removal or unrelated workloads. Roll back a known bad deployment only
after confirming schema compatibility. Record resolution, verification and
follow-up actions.

## PostgreSQL unavailable or degraded

Check PostgreSQL health, server connection errors, host disk capacity,
resource pressure, network and recent changes. `pg_isready` reports connection
readiness, not application correctness. Do not expose the database port or
print credentials while investigating. If disk is full, identify the cause and
free only approved non-database files; never delete PostgreSQL data or WAL.
Restore connectivity or capacity, then verify readiness and controlled
application read/write behavior. Escalate suspected corruption or host loss;
preserve volumes and follow [recovery](RECOVERY.md) on a separate target.
Do not restore over the live database. Document potential data loss.

## FCM delivery failure

Distinguish server startup/configuration failure from individual delivery
failures and provider outage; check server logs, Firebase status, egress and the
configured service-account secret's presence and permissions without printing
it. Verify the intended project and rotate/redeploy credentials through the
normal secret process if compromised or expired. Wake signals are content-free;
never add product data or tokens to diagnostics. Affected devices may receive
updates only when they next connect: communicate delayed wakeups. Validate with
a controlled test device, then monitor errors; do not bulk resend blindly.

## SMTP delivery failure

Check server error rates, provider status, DNS/egress and configured mail
sender/credentials without exposing messages or one-use action tokens.
The server intentionally fails mail-dependent account operations safely when
no mail gateway is configured; do not assume the Compose stack configures SMTP.
Restore the approved mail configuration or provider, then test verification
and password reset with a controlled mailbox. Ask affected users to request
fresh actions if needed; do not replay or disclose tokens. Monitor recovery and
communicate the impact on account workflows.
