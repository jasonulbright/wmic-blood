"""Check WMI and DNS outcomes in addition to the paired process streams."""
import base64
import hashlib
import json
import re

from paired import NATIVE_HASH, ROOT, WORK


def validate(data, binary):
    if data.get("binary") != binary:
        raise ValueError("Stale executable for effect probes")
    for name, size in (("class", 6), ("dns", 3)):
        results = data[name]
        if not isinstance(results, list) or len(results) != size:
            raise ValueError(f"Failed guest {name} probe: {results!r}")
    stem = "class WmicBloodDisposable23 "
    update, delete = stem + "set Marker=changed", stem + "delete"
    prompt = "/interactive:on "
    for row, expected in zip(data["class"], [
        (prompt + update, "n", "original"),
        (prompt + update, "y", "changed"),
        (prompt + delete, "n", "changed"),
        (prompt + delete, "y", "absent"),
        (update, "", "changed"),
        (delete, "", "absent"),
    ]):
        if (row["line"], row["reply"], row["marker"]) != expected:
            raise ValueError(f"Class state mismatch for {expected}")
    empty, matched, multiple = data["dns"]
    for count, row in enumerate(data["dns"]):
        if row["selected"] != count or row["launches"] != count:
            raise ValueError(f"Expected {count} configurations and ipconfig launches")
    if empty["line"] != 'nicconfig where "Index=0 AND Index=1" call FlushDns' or empty["cached"] is not True:
        raise ValueError("Empty selection failed to preserve the cached record")
    if not re.fullmatch(r'nicconfig where "Index=\d+" call FlushDns', matched["line"]) or matched["cached"] is not False:
        raise ValueError("Selected adapter failed to flush the cached record")
    indices = re.fullmatch(r'nicconfig where "Index=(\d+) OR Index=(\d+)" call FlushDns', multiple["line"])
    if not indices or int(indices[1]) == int(indices[2]) or multiple["cached"] is not False:
        raise ValueError("Two distinct adapters must flush a fresh DNS entry")
    single = base64.b64decode(matched["stdout"], validate=True)
    if not single or base64.b64decode(multiple["stdout"], validate=True) != single * 2:
        raise ValueError("Multi-adapter output must contain exactly two complete ipconfig results")
    rows = data["class"] + data["dns"]
    for row in rows:
        if row["code"] != 0:
            raise ValueError(f"Unexpected status for {row['line']}: {row['code']}")
        for key in ("stdout", "stderr"):
            base64.b64decode(row[key], validate=True)
    return rows


def main():
    binary = hashlib.sha256((ROOT / "out/wmicport.exe").read_bytes()).hexdigest().upper()
    def load(engine, expected):
        path = WORK / f"{engine}-effects.json"
        return validate(json.loads(path.read_text(encoding="utf-8-sig")), expected)

    native = load("native", NATIVE_HASH)
    blood = load("blood", binary)
    for index, (reference, actual) in enumerate(zip(native, blood)):
        if reference != actual:
            keys = [k for k in reference if reference[k] != actual.get(k)]
            raise ValueError(f"Effect case {index} differed in {keys}")
    print("Native effects matched: 6 class commands, 3 FlushDns selections")


if __name__ == "__main__":
    main()
