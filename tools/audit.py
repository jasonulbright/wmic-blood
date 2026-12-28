"""Account for every Microsoft capture through the controller and read-only help path."""
import base64
from collections import Counter
import io
import os
import re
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


def record(row, case, folder, status, out, err):
    checks = dict(status=int(status) == case["exit_status"],
                  stdout=out == stream(folder, case, "stdout"),
                  stderr=err == stream(folder, case, "stderr"))
    row["result"] = "exact" if all(checks.values()) else "different"
    if not all(checks.values()):
        row["differences"] = [k for k, v in checks.items() if not v]


def replay_node_file(folder, case, row, args):
    # Keep the original encoding, line endings and distinct entry count. Never
    # open the capture host's UNC path or send a query to its private address.
    match = re.fullmatch(r'/node:@"[^"]*\\(ascii|utf16)\.nodes" os get Caption', args)
    if not match:
        raise ValueError("Unexpected node-file command")
    stem = match[1]
    data = (folder.parent / "connections" / (stem + ".nodes")).read_bytes()
    codec = "utf-16-le" if stem == "utf16" else "ascii"
    old = "192.168.2.107".encode(codec)
    if data.count(old) != 1:
        raise ValueError("Unexpected node fixture")
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        nodes = Path(temp) / "local nodes.txt"
        nodes.write_bytes(data.replace(old, "127.0.0.1".encode(codec)))
        p = subprocess.run([OUT / "wmicport.exe", "live", REF / "assets",
                            f'/node:@"{nodes}" os get Caption', os.environ["COMPUTERNAME"]],
                           capture_output=True, stdin=subprocess.DEVNULL, timeout=30)
    row["transport"] = "local-loopback"
    record(row, case, folder, p.returncode, p.stdout, p.stderr)


def audit():
    batch, rows, pending = [], [], []
    for path in sorted((REF / "tests/fixtures").glob("*/capture.json")):
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        for case in data["cases"]:
            row = dict(suite=path.parent.name, id=case["id"])
            rows.append(row)
            args = base64.b64decode(case["arguments_utf16_base64"]).decode("utf-16le")
            if row["suite"] == "node-file-reference":
                replay_node_file(path.parent, case, row, args)
                continue
            if row["suite"] == "interactive-reference" or not args.strip():
                row["result"] = "shell"
                continue
            if re.match(r"^(?:/namespace:\\root\\WmicCompatMissingNamespace )?(class|path) ", args, re.I) and args.endswith(("/?", "-?")):
                proc = subprocess.run([OUT / "wmicport.exe", "schema-help", REF / "assets",
                                       args, os.environ["COMPUTERNAME"]], capture_output=True, timeout=30)
                row["layer"] = "help"
                record(row, case, path.parent, proc.returncode, proc.stdout, proc.stderr)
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
        record(row, case, folder, int(status), out, err)
    if buf.read():
        raise ValueError("Unexpected extra result")
    (OUT / "inventory.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
    import paired
    if any(paired.WORK.glob("*.jsonl")):
        for group in ("provider", "shell"):
            targets = {r["suite"] + "/" + r["id"]: r for r in rows if r["result"] == group}
            results = paired.compare(group)
            if set(targets) != {r["id"] for r in results}:
                raise ValueError("Guest cases do not match the current inventory")
            for result in results:
                targets[result["id"]].update(transport="native-25H2-" + group,
                                             result=result["result"], differences=result["differences"])
    else:
        print("Inventory only. No paired guest data, provider and shell checks deferred.")
    (OUT / "audit.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
    for suite in sorted({r["suite"] for r in rows}):
        print(suite, dict(Counter(r["result"] for r in rows if r["suite"] == suite)))
    print(len(rows), dict(Counter(r["result"] for r in rows)))
    if any(row["result"] in ("different", "timeout") for row in rows):
        raise SystemExit("Microsoft capture mismatch; see out/audit.json")


if __name__ == "__main__":
    audit()
