"""Exercise the loopback backend and PostgreSQL throughout a recorded soak."""

import json
import ssl
import subprocess
import time
from datetime import datetime, timezone


def verify_soak(stack, request, https_port, certificate, duration, output_path):
    context = ssl.create_default_context(cafile=str(certificate))
    url = f"https://127.0.0.1:{https_port}/actuator/health/readiness"
    started = time.monotonic()
    sample = 0
    expected_accounts = None
    containers = stack("ps", "--quiet", "server", "database", capture=True).stdout.split()
    if len(containers) != 2:
        raise RuntimeError("Expected one server and one database container")
    with output_path.open("x") as output:
        while True:
            elapsed = round(time.monotonic() - started, 2)
            row = {"sample": sample, "elapsed_seconds": elapsed, "utc": datetime.now(timezone.utc).isoformat()}
            try:
                if request(url, context=context) != {"status": "UP"}:
                    raise RuntimeError("Backend readiness was not UP")
                totals = stack(
                    "exec", "-T", "database", "psql", "-U", "mirrorline", "-d", "mirrorline",
                    "-XAt", "-c", "SELECT count(*) FROM account WHERE verified_at IS NOT NULL",
                    capture=True,
                ).stdout.strip()
                row["verified_accounts"] = int(totals)
                if row["verified_accounts"] < 1:
                    raise RuntimeError("Expected the verified synthetic smoke account")
                if expected_accounts is None:
                    expected_accounts = row["verified_accounts"]
                if row["verified_accounts"] != expected_accounts:
                    raise RuntimeError("The verified account count changed during the soak")
                resources = subprocess.check_output(
                    ["docker", "stats", "--no-stream", "--format", "{{json .}}", *containers],
                    text=True, timeout=15,
                )
                row["resources"] = [
                    {"container": stats["Name"], "cpu": stats["CPUPerc"], "memory": stats["MemUsage"]}
                    for stats in map(json.loads, resources.splitlines())
                ]
                if len(row["resources"]) != len(containers):
                    raise RuntimeError("Docker stats missed a soak container")
                row["status"] = "PASS"
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError):
                row["status"] = "FAIL"
                raise
            finally:
                output.write(json.dumps(row) + "\n")
                output.flush()
            sample += 1
            remaining = duration - (time.monotonic() - started)
            if remaining <= 0:
                break
            time.sleep(min(60, remaining))
    print(f"PASS: soak ran for {time.monotonic() - started:.1f} seconds, {sample} successful samples", flush=True)
