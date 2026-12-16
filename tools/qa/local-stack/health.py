"""Check public health signals while the disposable database is unavailable."""

import ssl


def verify_health(stack, request, retry, https_port, certificate):
    context = ssl.create_default_context(cafile=str(certificate))
    actuator = f"https://127.0.0.1:{https_port}/actuator"

    def health(endpoint, status, code=200, timeout=4):
        result = request(f"{actuator}/health/{endpoint}", code, context=context, timeout=timeout)
        if result != {"status": status}:
            raise RuntimeError(f"Expected a detail-free {status} response from {endpoint}")
        return True

    health("liveness", "UP")
    health("readiness", "UP")
    request(f"{actuator}/env", 404, context=context)
    stack("stop", "--timeout", "1", "database")
    try:
        health("liveness", "UP")
        health("readiness", "DOWN", 503, timeout=45)
    finally:
        stack("start", "database")
    retry(lambda: health("readiness", "UP"))
    health("liveness", "UP")
    print("PASS: liveness stayed up; readiness reported unavailable and recovered without exposing details", flush=True)
