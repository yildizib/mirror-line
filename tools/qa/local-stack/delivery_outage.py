"""Verify that an accepted status survives a local interruption of the TLS delivery route."""

import time
from contextlib import contextmanager


def status_rows(stack):
    rows = stack(
        "exec", "-T", "database", "psql", "-U", "mirrorline", "-d", "mirrorline", "-XAt", "-c",
        "SELECT id, acknowledged_at IS NOT NULL FROM delivery_queue "
        "WHERE permission = 'view-status' ORDER BY id",
        capture=True,
    ).stdout.strip()
    return [tuple(row.split("|")) for row in rows.splitlines()]


@contextmanager
def tls_interruption(stack):
    stack("stop", "--timeout", "1", "tls")
    try:
        yield
    finally:
        stack("start", "tls")


def verify_outage(stack, primary, wait_for_tls, sync):
    pending = status_rows(stack)
    if len(pending) != 1 or pending[0][1] != "f":
        raise RuntimeError("Expected exactly one accepted, unacknowledged status before the interruption")
    with tls_interruption(stack):
        primary.tap("Sync encrypted delivery", scroll=True)
        primary.find("Sync unavailable. Retry encrypted delivery.", scroll=True)
        if status_rows(stack) != pending:
            raise RuntimeError("The queued status changed while delivery was unavailable")
    print("PASS: unavailable TLS delivery preserved the pending PostgreSQL row", flush=True)
    wait_for_tls()
    sync()
    acknowledged = [(pending[0][0], "t")]
    if status_rows(stack) != acknowledged:
        raise RuntimeError("Recovery did not acknowledge the original status exactly once")
    # Pairing, key checks, and repeated sync share the challenge's fixed window.
    time.sleep(61 - time.time() % 60)
    primary.tap("Sync encrypted delivery", scroll=True)
    primary.find("No pending device status.", scroll=True)
    if status_rows(stack) != acknowledged:
        raise RuntimeError("Repeated sync changed the acknowledged queue")
    print("PASS: restored TLS acknowledged the original event; repeated sync returned no pending status", flush=True)
