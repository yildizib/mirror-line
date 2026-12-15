"""Pair two disposable API 37 emulators and deliver an encrypted status sample."""

import re
import subprocess
import time
import xml.etree.ElementTree as ET


APP = "io.github.yildizib.mirrorline"
ACTIVE_LINK = re.compile(r"Source [0-9a-f]+ · Active")
PAIRING_CODE = re.compile(r"[0-9A-F]{4}-[0-9A-F]{4}")


class Device:
    def __init__(self, serial, avd):
        if not re.fullmatch(r"emulator-\d+", serial):
            raise ValueError("Only disposable Android emulator serials are supported")
        self.serial = serial
        if self.adb("emu", "avd", "name").splitlines()[0] != avd:
            raise RuntimeError(f"Unexpected AVD on {serial}")
        if self.shell("getprop", "sys.boot_completed") != "1":
            raise RuntimeError(f"AVD has not finished booting: {avd}")

    def adb(self, *arguments):
        return subprocess.check_output(
            ["adb", "-s", self.serial, *arguments], stdin=subprocess.DEVNULL, text=True, timeout=120,
        ).strip()

    def shell(self, *arguments):
        return self.adb("shell", *arguments)

    def launch(self):
        self.shell("am", "force-stop", APP)
        self.shell("am", "start", "-W", "-n", f"{APP}/.MainActivity", "--ez", "local_registration", "true")

    def install(self, apk, certificate):
        self.adb("install", str(apk))
        subprocess.run(
            ["adb", "-s", self.serial, "shell", "-T",
             f"run-as {APP} sh -c 'mkdir -p files && cat > files/delivery-fixture.crt'"],
            input=certificate.read_bytes(), check=True, timeout=15,
        )

    def nodes(self):
        path = "/data/local/tmp/mirrorline-local-qa.xml"
        self.shell("uiautomator", "dump", path)
        return list(ET.fromstring(self.shell("cat", path)).iter("node"))

    def find(self, label, scroll=False):
        matches = (lambda value: value == label) if isinstance(label, str) else label
        for _ in range(8):
            try:
                node = next((n for n in self.nodes() if matches(n.get("text", ""))), None)
            except (subprocess.CalledProcessError, ET.ParseError):
                continue
            if node is not None:
                return node
            if scroll:
                self.shell("input", "swipe", "850", "1900", "850", "1350", "350")
        description = label if isinstance(label, str) else "matching element"
        raise RuntimeError(f"{self.serial}: did not find {description}")

    def tap(self, label, scroll=False):
        self.tap_node(self.find(label, scroll))

    def tap_node(self, node):
        left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
        self.shell("input", "tap", str((left + right) // 2), str((top + bottom) // 2))

    def enter(self, label, value):
        self.tap(label)
        time.sleep(0.7)
        self.shell("input", "text", value)
        self.shell("input", "keyevent", "4")


def pair(source, primary, email, password):
    primary.tap("Sign in")
    primary.enter("Email", email)
    primary.enter("Password", password)
    primary.find("•" * len(password))
    primary.tap_node([n for n in primary.nodes() if n.get("text") == "Sign in"][-1])
    primary.find("Your devices")
    source.tap("Set up as a Source")
    primary.tap("Pair a Source")
    source.tap("Generate pairing QR")
    label = source.find(lambda value: value.startswith("Manual pairing code: "))
    primary.enter("Pairing code (XXXX-XXXX)", label.get("text").split(": ", 1)[1])
    primary.tap("Use pairing code")
    primary.find(lambda value: value.startswith("Compare this code"))
    source.tap("Check pairing status")
    if source.find(PAIRING_CODE.fullmatch).get("text") != primary.find(PAIRING_CODE.fullmatch).get("text"):
        raise RuntimeError("The two devices display different pairing verification codes")
    source.tap("Codes match on Source")
    primary.tap("Check pairing status")
    primary.tap("Codes match — approve Source")
    primary.find(lambda value: value.startswith("Source linked"))
    source.tap("Check pairing status")
    source.find("Sharing settings")
    print("PASS: Source and Primary verified the comparison code and completed pairing", flush=True)


def sync_status(primary):
    primary.tap("Sync encrypted delivery", scroll=True)
    primary.find("Device status committed and acknowledged.", scroll=True)


def show_status(primary, level=19):
    action = "Show latest device status"
    denied = "No authorized device status available."

    def observation(value):
        return value.startswith(f"Battery {level}% · not charging") and "observed" in value

    primary.tap(action, scroll=True)
    result = primary.find(lambda value: value == denied or observation(value), scroll=True)
    if result.get("text") == denied:
        # A recently paired challenge may still be in its shared request window.
        time.sleep(61 - time.time() % 60)
        primary.tap(action, scroll=True)
        primary.find(observation, scroll=True)


def set_status_consent(source, enabled):
    label = "View battery and connection"
    source.find(label, scroll=True)
    shown = source.nodes()
    index = next(index for index, node in enumerate(shown) if node.get("text") == label)
    checkbox = next(node for node in shown[index:] if node.get("checkable") == "true")
    if (checkbox.get("checked") == "true") != enabled:
        source.tap_node(checkbox)
    source.tap("Save sharing permissions", scroll=True)


def queue_status(source, level):
    source.shell("cmd", "battery", "set", "level", str(level))
    source.find(lambda value: value.startswith(f"Battery {level}% · not charging"), scroll=True)
    source.tap("Send encrypted device status", scroll=True)
    source.find("Encrypted device status queued.", scroll=True)


def deliver_status(source, primary, outage, privacy):
    set_status_consent(source, enabled=True)
    primary.launch()
    primary.tap("Manage Source links", scroll=True)
    primary.find(ACTIVE_LINK.fullmatch, scroll=True)
    primary.tap("Check encrypted delivery", scroll=True)
    primary.find(lambda value: "delivery key" in value.lower(), scroll=True)
    try:
        source.shell("cmd", "battery", "unplug")
        source.shell("cmd", "battery", "set", "status", "3")
        queue_status(source, 19)
        if outage is None:
            sync_status(primary)
        else:
            outage(primary, lambda: sync_status(primary))
        show_status(primary)
        if privacy is not None:
            privacy(source, primary, queue_status, set_status_consent)
    finally:
        source.shell("cmd", "battery", "reset")
    print("PASS: encrypted status was queued, committed, acknowledged and displayed", flush=True)


def run_paired(apk, certificate, source_identity, primary_identity, credentials, outage, privacy, lifecycle=None):
    source_serial, source_avd = source_identity
    primary_serial, primary_avd = primary_identity
    if source_serial == primary_serial or source_avd == primary_avd:
        raise ValueError("Source and Primary must be distinct AVDs")
    source = Device(source_serial, source_avd)
    primary = Device(primary_serial, primary_avd)
    for device in (source, primary):
        if device.shell("pm", "list", "packages", APP):
            raise RuntimeError(f"The paired fixture requires a clean install on {device.serial}")
    for device in (source, primary):
        device.install(apk, certificate)
        device.launch()
    pair(source, primary, *credentials)
    deliver_status(source, primary, outage, privacy)
    if lifecycle is not None:
        lifecycle(source, primary, queue_status, sync_status, show_status)
