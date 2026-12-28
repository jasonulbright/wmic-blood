"""Compare local OS reads only. Reject every command outside the bounded GET grammar."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import re

from parity import ROOT, REF, run, comparable

READ = re.compile(
    r"""\s*(?:os|path\s+win32_operatingsystem(?:=@)?)\s+"""
    r"""(?:where\s+"[a-z0-9_.% '<>=()]+"\s+)?get\s+[a-z, \t]+"""
    r"""(?:/(?:value|format:[a-z]+))?\s*""", re.I | re.ASCII)


def check(case):
    line = case["arguments"]
    if not READ.fullmatch(line):
        raise ValueError(case["id"])
    reference = run(line, reference=True)
    actual = run(line)
    raw_match = actual == reference
    reference = comparable(line, reference)
    actual = comparable(line, actual)
    diff = [key for key, a, b in zip(("status", "out", "err"), reference, actual) if a != b]
    return dict(raw_match=raw_match, id=case["id"], category=case["category"], format=line.split("/")[-1]
                if "/" in line else "default", differences=diff)


if __name__ == "__main__":
    manifest = REF / "tests/fixtures/compatibility-cases.json"
    cases = [c for c in json.loads(manifest.read_text(encoding="utf-8"))["cases"]
             if c["category"] in ("query-format", "where-filter", "whitespace")]
    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(check, cases))
    (ROOT / "out/reads.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
    for field in ("category", "format"):
        print(Counter((r[field], bool(r["differences"])) for r in rows))
    print("Exact", sum(r["raw_match"] for r in rows), "of", len(rows))
    print("After normalizing XML STARTTIME", sum(not r["differences"] for r in rows), "of", len(rows))
    if any(row["differences"] for row in rows):
        raise SystemExit("Review secondary read differences against native WMIC in out/reads.json")
