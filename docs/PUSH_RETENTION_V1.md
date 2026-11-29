# Push wake-up and retention (T9)

The relay transaction enqueues one durable wake job per recipient account and
device when a new envelope is accepted. Token registration also schedules a wake
check. The queue contains only routing identifiers and delivery bookkeeping;
current FCM tokens are looked up from active devices when a job is claimed.

FCM receives an opaque token and exactly one data field, `signal: sync`.
There is no notification body, message ID, key material, ciphertext, or product
content. Wake signals use a common collapse key and a 60-second provider TTL.
The signal is advisory: mailbox pull authorization and durable recipient replay
checks govern actual product dispatch.

## Jobs and retries

* Wake scheduler: every five seconds by default, at most 50 claims per sweep.
  Workers claim with `FOR UPDATE SKIP LOCKED` and a two-minute lease, commit
  before contacting FCM, and use a lease ID to reject stale completions.
* Provider failure is retried after exponential delays starting at five
  seconds, capped at 15 minutes. A newly accepted envelope coalesces into an
  existing job without bypassing its retry delay. Successful completion
  preserves a newer queued generation. A crashed or timed-out worker may
  deliver another generic signal after lease recovery; this is not exactly-once
  provider delivery.
* The sync retention sweep runs every 60 seconds by default. It deletes mailbox
  rows at the immutable server expiry boundary, retains separate sender-scoped
  digest records for eight days from server acceptance, removes idle wake jobs, expires due pairing sessions with a
  single audit event, and deletes expired pairing/revocation idempotency rows.
  Batches are bounded to 1,000 rows and skip locked rows. Mailbox reads exclude
  expired content even between maintenance sweeps.
* Existing session and one-year audit retention and key-overlap transitions are
  also scheduled. A failing key account does not stop processing other accounts.
  The mobile app root runs local replay tombstone cleanup at startup and hourly
  while running, preserving the eight-day replay window and retrying failures
  without overlapping sweeps.

Each server sweep records `mirrorline.maintenance.runs` counters with fixed
`job` and `result` tags. Provider errors and SQL exceptions are represented by
generic failure/retry counts, with no token, product content, or exception
details in the maintenance diagnostic message. Retention is not extended by
failed or delayed jobs. The scheduler pool separates network wake processing
from other maintenance jobs.

Default scheduling intervals can be overridden with
`mirrorline.push-wake-delay-ms`, `mirrorline.sync-retention-delay-ms`,
`mirrorline.security-retention-delay-ms`, and `mirrorline.key-lifecycle-sweep-ms`.
Production FCM configuration uses application-default credentials supplied
outside the repository. Development uses the existing no-op push provider.

Actual FCM delivery requires production credentials and real device
registration. Deterministic integration tests use synthetic tokens and a
provider substitute. Durable mobile envelope processing and actual receipt of
wake signals remain part of the subsequent mobile integration acceptance.
