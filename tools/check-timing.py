"""Check bounded live observations from guest-timing.ps1 on the paired VM."""
import hashlib
import json

from paired import WORK, ROOT, NATIVE_HASH


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def check_writes(data):
    names = data["names"]
    require(len(set(names)) == len(names) == 2, "Expected two distinct variables")
    actions = {"set VariableValue=b": ("b", "Property(s) update successful."),
               "delete": ("-", "Instance deletion successful.")}
    require([w["verb"] for w in data["writes"]] == list(actions), "Missing write case")
    normalized = []
    for row in data["writes"]:
        verb = row["verb"]
        value, message = actions[verb]
        prompts = [row["first"], row["second"]]
        order = []
        for prompt in prompts:
            matches = [i for i, name in enumerate(names) if f'Name="{name}"' in prompt]
            require(len(matches) == 1, f"{verb}: wrong target")
            order.append(matches[0])
        require(sorted(order) == [0, 1], f"{verb}: repeated target")
        mid = ["a", "a"]
        mid[order[0]] = value
        require(row["mid"].split(",") == mid and row["final"].split(",") == [value, value],
                f"{verb}: wrong state at confirmation or exit")
        require(row["code"] == 0 and not row["err"], f"{verb}: command failed")
        require(row["early"] and row.get("before", "").endswith(message + "\r\r\n")
                and row["before"].count(message) == 1 and row["result"].startswith(row["before"])
                and row["result"].count(message) == 2, f"{verb}: delayed or duplicated output")
        # Replace only the two unique names and allow either provider enumeration order.
        for text in prompts + [row["before"], row["result"]]:
            for rank, index in enumerate(order):
                text = text.replace(f'Name="{names[index]}"', f'Name="{rank}"')
            normalized.append(text)
    return normalized


def check_intervals(rows):
    delays = {0: 0, 1: 1000, 4294967: None, 4294968: 704, 4294969: 1704, 536870912: 0}
    require([r["seconds"] for r in rows] == list(delays), "Missing interval case")
    for row in rows:
        seconds, ms = row["seconds"], row["ms"]
        expected = delays[seconds]
        require(not row["err"], f"EVERY:{seconds}: unexpected diagnostic")
        if expected is None:
            require(not row["done"] and row["headers"] == 1 and ms >= 3100,
                    "Below-boundary wait finished early")
        else:
            require(row["done"] and row["code"] == 0 and row["headers"] == 2,
                    f"EVERY:{seconds}: expected two tables")
            # First header through process exit includes query and shutdown overhead.
            require(expected - 100 <= ms < expected + 650, f"EVERY:{seconds}: observed {ms} ms")


def main():
    signatures = []
    for engine, binary in [("native", NATIVE_HASH), ("blood", hashlib.sha256(
            (ROOT / "out/wmicport.exe").read_bytes()).hexdigest().upper())]:
        data = json.loads((WORK / f"{engine}-timing.json").read_text(encoding="utf-8-sig"))
        require(data["binary"] == binary, f"Stale {engine} timing capture")
        signatures.append(check_writes(data))
        check_intervals(data["intervals"])
        print(engine, "SET/DELETE complete before second answer, interval ms",
              [r["ms"] for r in data["intervals"]])
    require(signatures[0] == signatures[1], "Prompt or write result mismatch")


if __name__ == "__main__":
    main()
