"""Verify Android notification metadata using two fixture APKs on the isolated API 37 AVD."""

import re
import subprocess
import sys
import time
from pathlib import Path


PUBLISHER = "io.github.yildizib.mirrorline.probe.publisher"
LISTENER = "io.github.yildizib.mirrorline.probe.listener"
COMPONENT = f"{LISTENER}/mirrorline.probe.Listener"
TAG = "MirrorLineNotifProbe"


def main(serial: str, apk_dir: Path) -> None:
    def adb(*args: str) -> str:
        return subprocess.check_output(["adb", "-s", serial, *args], text=True, timeout=45).strip()

    def logs() -> str:
        return adb("logcat", "-d", "-v", "brief", "-s", f"{TAG}:I")

    def wait_log(pattern: str) -> re.Match:
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            match = re.search(pattern, logs(), re.MULTILINE)
            if match:
                return match
            time.sleep(0.25)
        raise AssertionError(f"Missing probe observation: {pattern}\n{logs()}")

    def post(notification_id: int, kind: str) -> None:
        adb("shell", "am", "broadcast", "--include-stopped-packages", "-n",
            f"{PUBLISHER}/mirrorline.probe.Publisher", "--ei", "id", str(notification_id), "--es", "kind", kind)
        if kind != "remove":
            wait_log(rf"publisher posted id={notification_id} kind={kind}$")

    def access(command: str) -> None:
        adb("shell", "cmd", "notification", command, COMPONENT)
        enabled = command == "allow_listener"
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            listeners = adb("shell", "settings", "get", "secure", "enabled_notification_listeners")
            if (COMPONENT in listeners) == enabled:
                return
            time.sleep(0.25)
        raise AssertionError(f"Listener access did not change: {command}")

    assert adb("emu", "avd", "name").splitlines()[0] == "MirrorLineNotificationProbe"
    assert adb("shell", "getprop", "ro.build.version.sdk") == "37"
    adb("install", "-r", str(apk_dir / "publisher.apk"))
    adb("install", "-r", str(apk_dir / "listener.apk"))
    adb("shell", "pm", "grant", PUBLISHER, "android.permission.POST_NOTIFICATIONS")
    access("disallow_listener")
    adb("logcat", "-c")
    post(90, "message")
    time.sleep(1)
    assert "listener posted id=90 " not in logs()
    print("Denied listener: publisher posted; no listener callback before opt-in.", flush=True)
    access("allow_listener")
    try:
        wait_log(r"listener connected$")
        post(90, "remove")
        post(1, "message")
        created = wait_log(r"listener posted id=1 kind=message key=(\S+) group=fixture-thread .* messaging=true remoteInput=true$")
        post(1, "updated")
        updated = wait_log(r"listener posted id=1 kind=updated key=(\S+) group=fixture-thread .* messaging=true remoteInput=true$")
        assert created[1] == updated[1]
        post(1, "remove")
        wait_log(r"listener removed id=1 reason=\d+ active=false$")
        print("Allowed listener: post/update share a key; requested group is present; removal clears the active key.", flush=True)

        post(2, "ungrouped")
        wait_log(r"listener posted id=2 kind=ungrouped .* group=null .* remoteInput=false$")
        post(3, "service")
        wait_log(r"listener posted id=3 kind=service .* category=service ongoing=true")
        post(4, "media")
        wait_log(r"listener posted id=4 kind=media .* media=true")
        post(5, "progress")
        wait_log(r"listener posted id=5 kind=progress .* progress=100")
        print("Ungrouped message: no group or RemoteInput. Service, media and progress: distinct filter metadata.", flush=True)
        post(6, "reply-check")
        wait_log(r"publisher reply id=6 matched=true$")
        assert len(re.findall(r"publisher reply id=6 ", logs())) == 1
        print("Active mutable RemoteInput delivered the exact synthetic reply once.", flush=True)
    finally:
        access("disallow_listener")
    post(91, "message")
    time.sleep(1)
    assert "listener posted id=91 " not in logs()
    print("Revoked listener: publisher posted; no listener callback after removal of access.", flush=True)
    print(logs())


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]).resolve())
