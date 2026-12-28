"""Replay selected Microsoft captures without executing the Rust reference."""
from parity import native_result, CLASS_ASSOC
import base64
import json
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
ref = root / ".ref/wmic"
sheets = root / ".ref/ms-xsl"
host = os.environ["COMPUTERNAME"]
checks = {
    "schema": ("class-get", "os-writeable", "os-full", "os-list-default"),
    "syntax": ("class-get",),
    "connection": ("auth-conflict",),
    "trace": ("alias-unknown", "help"),
    "fallback": ("positional-and-where",),
    "rea-25": ("boundary-1",),
}
count = 0
for suite, ids in checks.items():
    folder = ref / "tests/fixtures" / (suite + "-reference")
    capture = json.loads((folder / "capture.json").read_text(encoding="utf-8"))
    source = capture["profile"]["computer"].encode()
    cases = {case["id"]: case for case in capture["cases"]}
    for name in ids:
        case = cases[name]
        args = base64.b64decode(case["arguments_utf16_base64"]).decode("utf-16-le")
        p = subprocess.run([root / "out/wmicport.exe", "live", ref / "assets", args, capture["profile"]["computer"] if suite == "connection" else host, sheets],
                           capture_output=True, stdin=subprocess.DEVNULL, timeout=30)
        failures = []
        if p.returncode & 0xffffffff != case["exit_status"]:
            failures.append("exit status")
        for channel in ("stdout", "stderr"):
            expected = (folder / case[channel]["file"]).read_bytes()
            expected = expected.replace(b"Node - " + source + b"\r", b"Node - " + host.encode() + b"\r")
            if getattr(p, channel) != expected:
                failures.append(channel)
        if failures:
            raise SystemExit(f"{suite}/{name} differs in {failures}")
        count += 1
for line in (CLASS_ASSOC, "alias OS SeeAlso", "alias OS call SeeAlso"):
    p = subprocess.run([root / "out/wmicport.exe", "live", ref / "assets", line, host, sheets],
                       capture_output=True, stdin=subprocess.DEVNULL, timeout=30)
    if not native_result(line, (p.returncode, p.stdout, p.stderr)):
        raise SystemExit(f"Native mismatch: {line}")
    count += 1
print(f"Microsoft capture checks passed: {count}")
