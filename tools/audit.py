"""Account for every Microsoft capture without executing fixture commands."""
import base64
from collections import Counter
import io
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / ".ref/wmic"
OUT = ROOT / "out"


def stream(folder, case, name):
    if name in case:
        return (folder / case[name]["file"]).read_bytes()
    return base64.b64decode(case[name + "_base64"])


def audit():
    batch, rows, pending = [], [], []
    for path in sorted((REF / "tests/fixtures").glob("*/capture.json")):
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        for case in data["cases"]:
            row = dict(suite=path.parent.name, id=case["id"])
            rows.append(row)
            args = base64.b64decode(case["arguments_utf16_base64"]).decode("utf-16le")
            if row["suite"] == "interactive-reference" or not args.strip():
                row["result"] = "shell"
                continue
            batch.append(dict(node=data["profile"]["computer"], args=args))
            pending.append((path.parent, case, row))

    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        source = Path(tmp) / "batch.json"
        source.write_text(json.dumps(batch), encoding="utf-8")
        raw = subprocess.check_output([OUT / "wmicport.exe", "audit", REF / "assets", source])
    buf = io.BytesIO(raw)
    for folder, case, row in pending:
        status, n, m = buf.readline().split()
        out, err = buf.read(int(n)), buf.read(int(m))
        if len(out) != int(n) or len(err) != int(m):
            raise ValueError("Truncated result")
        if status == b"provider":
            row["result"] = "provider"
            continue
        checks = dict(status=int(status) == case["exit_status"],
                      stdout=out == stream(folder, case, "stdout"),
                      stderr=err == stream(folder, case, "stderr"))
        row["result"] = "exact" if all(checks.values()) else "different"
        if not all(checks.values()):
            row["differences"] = [k for k, v in checks.items() if not v]
    if buf.read():
        raise ValueError("Unexpected extra result")
    (OUT / "audit.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
    for suite in sorted({r["suite"] for r in rows}):
        print(suite, dict(Counter(r["result"] for r in rows if r["suite"] == suite)))
    print(len(rows), dict(Counter(r["result"] for r in rows)))


if __name__ == "__main__":
    audit()
