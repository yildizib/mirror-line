"""Verify paired identity and status delivery after an Android emulator reboot."""

import subprocess
import time


def reopen_primary(primary):
    primary.launch()
    primary.tap("Manage Source links", scroll=True)


def wait_for_reboot(device, old_count):
    deadline = time.monotonic() + 150
    while time.monotonic() < deadline:
        try:
            booted = device.shell("getprop", "sys.boot_completed") == "1"
            count = device.shell("settings", "get", "global", "boot_count") if booted else old_count
            if count.isdecimal() and int(count) > int(old_count):
                device.shell("input", "keyevent", "KEYCODE_WAKEUP")
                device.shell("wm", "dismiss-keyguard")
                return
        except subprocess.CalledProcessError:
            pass
        time.sleep(1)
    raise RuntimeError(f"Emulator did not finish rebooting: {device.serial}")


def verify_lifecycle(source, primary, queue, sync, show):
    # Leave the initial pairing and delivery requests in their own server window.
    time.sleep(61 - time.time() % 60)
    reopen_primary(primary)
    show(primary)
    print("PASS: Primary process reopen retained the protected observation", flush=True)

    devices = (source, primary)
    boots = [device.shell("settings", "get", "global", "boot_count") for device in devices]
    if not all(count.isdecimal() for count in boots):
        raise RuntimeError("Could not read emulator boot counts")
    for device in devices:
        device.adb("reboot")
    for device, boot_count in zip(devices, boots):
        wait_for_reboot(device, boot_count)
    reopen_primary(primary)
    show(primary)
    print("PASS: paired Primary and its protected status survived emulator reboot", flush=True)

    source.launch()
    source.tap("Set up as a Source")
    source.find("Sharing settings")
    try:
        source.shell("cmd", "battery", "unplug")
        source.shell("cmd", "battery", "set", "status", "3")
        queue(source, 18)
        reopen_primary(primary)
        sync(primary)
        show(primary, 18)
    finally:
        source.shell("cmd", "battery", "reset")
    print("PASS: Source route re-entry resumed encrypted delivery after reboot", flush=True)
