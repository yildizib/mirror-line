"""Verify that a revoked status grant hides previously visible and pending data."""

import time


def verify_privacy(source, primary, queue, consent, read_rows):
    # Pairing progress and consent changes share a server-side fixed window.
    time.sleep(61 - time.time() % 60)
    source.launch()
    source.tap("Set up as a Source")
    source.find("Sharing settings")
    queue(source, 18)
    before = read_rows()
    if len(before) != 2 or [state for _, state in before] != ["t", "f"]:
        raise RuntimeError("Expected one acknowledged and one pending status before revocation")

    source.launch()
    source.tap("Set up as a Source")
    source.find("Sharing settings")
    consent(source, False)
    primary.launch()
    primary.tap("Manage Source links", scroll=True)
    primary.tap("Show latest device status", scroll=True)
    primary.find("No authorized device status available.", scroll=True)
    primary.launch()
    primary.tap("Manage Source links", scroll=True)
    primary.tap("Sync encrypted delivery", scroll=True)
    primary.find("Source has not allowed device status sharing.", scroll=True)
    if read_rows() != before:
        raise RuntimeError("Revocation changed the protected queue or acknowledged the pending status")
    print("PASS: revocation hid stored status and prevented pending delivery", flush=True)
