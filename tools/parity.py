"""Compare raw stdout, stderr and unsigned status with the pinned local Rust build."""
import os
import uuid
import winreg
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / ".ref/wmic"
EXE = ROOT / "out/wmicport.exe"


def run(line, data=b"", reference=False):
    args = (f'"{REF}/target/debug/wmic.exe" {line}' if reference else
            [EXE, "live", REF / "assets", line, os.environ["COMPUTERNAME"]])
    p = subprocess.run(args, input=data, capture_output=True, timeout=30)
    return p.returncode, p.stdout, p.stderr


def compare(line, data=b""):
    expected = run(line, data, True)
    actual = run(line, data)
    if expected != actual:
        for key, a, b in zip(("status", "stdout", "stderr"), expected, actual):
            if a != b:
                print(line, key, repr(a)[:200], repr(b)[:200])
        return False
    return True


ABSENT = "BloodAbsent_" + uuid.uuid4().hex
CASES = [
    "os get Caption,caption /format:csv",
    'path Win32_Process.Handle="0" assoc',
    "path Win32_OperatingSystem=@ get Caption",
    "process where ProcessId=0 call GetOwner",
    "os list system /format:list",
    "class Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem",
    "class MissingWmicClass assoc",
    "alias where FriendlyName='OS' call SeeAlso",
    "/interactive:on class Win32_Process set InvalidBloodProperty=1",
    f"class {ABSENT} set Name=Test",
    f"class {ABSENT} delete",

    "alias OS assoc",
    "process where ProcessId=4294967294 assoc",
    "process where ProcessId=0 assoc /resultclass:Win32_Nope",
    "class Win32_OperatingSystem assoc /resultclass:Win32_Nope",
    "logicaldisk where DeviceID='C:' assoc /assocclass:Win32_LogicalDiskToPartition /resultclass:Win32_DiskPartition /resultrole:Antecedent",

    "alias OS call SeeAlso",
    "alias MissingBloodAlias call SeeAlso",
    'nicconfig where "Index=0 AND Index=1" call FlushDns',
]


OWNER = "/interactive:on process where ProcessId=0 call GetOwner"
PROMPTS = [(OWNER, reply) for reply in (b"", b"n\r\n", b"yes\r\n", b"?\r\ny\r\n", b"Y\n")]
PROMPTS += [
    ('/interactive:on process where "ProcessId=0 OR ProcessId=4" call GetOwner', b"y\ny\n"),
    (OWNER.lower(), b"y\n"),
    ("/interactive:on class Win32_Process call GetOwner", b"y\n"),
    ("/interactive:on environment create name=1", b"n\n"),
    ("/interactive:on environment create name=1", b"y\n"),
    ("/interactive:on os get Caption", b""),
    ("/interactive:on process where ProcessId=4294967294 call GetOwner", b"n\n"),
]


def interactive_cycle():
    """Replay identical operations and check the user value after every decision."""
    name = "WMICBLOOD_" + uuid.uuid4().hex
    user = os.environ["USERDOMAIN"] + "\\" + os.environ["USERNAME"]
    create = f'/interactive:on environment create name="{name}",variablevalue="a",username="{user}"'
    target = f"environment where Name='{name}'"
    update = "/interactive:on " + target + " set VariableValue=b"
    delete = target + " delete /interactive"
    steps = [(create, b"n\n", None), (create, b"y\n", "a"),
             (update, b"n\n", "a"), (update, b"y\n", "b"),
             (delete, b"n\n", "b"), (delete, b"y\n", None)]
    results = []
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
        def value():
            try:
                return winreg.QueryValueEx(key, name)[0]
            except FileNotFoundError:
                return None
        if value() is not None:
            raise RuntimeError("Test name in use")
        try:
            for ref in [True, False]:
                outputs = []
                for line, reply, want in steps:
                    result = run(line, reply, ref)
                    if result[0] or value() != want:
                        raise RuntimeError((line, result, value(), want))
                    outputs.append(result)
                results.append(outputs)
        finally:
            if value() is not None:
                run(target + " delete")
                if value() is not None:
                    raise RuntimeError("Cleanup failed for " + name)
    for i, (a, b) in enumerate(zip(*results)):
        if a != b:
            print("Environment step", i, a, b)
    return results[0] == results[1]


if __name__ == "__main__":
    tests = [(line, b"") for line in CASES] + PROMPTS
    passed = sum(compare(*case) for case in tests)
    print(f"Reference comparisons {passed}/{len(tests)}")
    cycle = interactive_cycle()
    print("Interactive environment cycle", cycle)
    raise SystemExit(int(passed != len(tests) or not cycle))
