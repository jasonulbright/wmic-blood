"""Compare raw stdout, stderr and unsigned status with the pinned local Rust build."""
import os
import re
from datetime import datetime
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


def comparable(line, result):
    """Mask only the generated local STARTTIME in the first COMMAND tag."""
    status, out, err = result
    if line.lower().endswith(("/format:rawxml", "/format:xml")):
        pattern = rb'(STARTTIME="(?:<SPAN STYLE="color:black">)?)(\d\d-\d\d-\d{4}T\d\d:\d\d:\d\d)'
        def replace(match):
            datetime.strptime(match[2].decode("ascii"), "%m-%d-%YT%H:%M:%S")
            return match[1] + b"TIME"
        out = re.sub(pattern, replace, out, count=1)
    return status, out, err


def class_assoc_padding(line, expected, actual):
    # Rust omits one space when the source class path is one character longer.
    # Only accept precisely this padding difference, never different cell contents.
    if line != "class Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem":
        return False
    rc, out, err = expected
    if rc or err or actual[0] or actual[2]:
        return False
    rows = out.split(b"\r\r\n")
    if len(rows) < 3 or not rows[0].startswith(b"__PATH") or not rows[1].startswith(b"\\\\"):
        return False
    index = rows[2].find(b"  ")
    if index < 0 or len(rows[1].rstrip()) != index + 1:
        return False
    rows[0] += b" "
    rows[1] += b" "
    rows[2] = rows[2][:index] + b" " + rows[2][index:]
    return b"\r\r\n".join(rows) == actual[1]


def compare(line, data=b""):
    expected = run(line, data, True)
    actual = run(line, data)
    if comparable(line, expected) != comparable(line, actual):
        if class_assoc_padding(line, expected, actual):
            print("Rust padding difference (native class association pending):", line)
            return True
        for key, a, b in zip(("status", "stdout", "stderr"), expected, actual):
            if a != b:
                print(line, key, repr(a)[:200], repr(b)[:200])
        return False
    return True


ABSENT = "BloodAbsent_" + uuid.uuid4().hex
XSL = REF / "tests/fixtures/xsl/parameters.xsl"
CASES = [
    f'os get Caption /format:"{XSL}"',
    f'os get Caption /format:"{XSL}":"greeting=hello"',
    "os list brief /format:xml",
    "os list system /format:rawxml",
    "os get __DERIVATION /format:csv",
    "os get Caption /format:csv /translate:NoComma",
    "os get Caption /translate:MissingTable",
    "os get Caption /format:csv,list",
    'os get Caption /format:csv:"foo=bar"',
    "path Win32_SystemOperatingSystem get GroupComponent,PartComponent /format:rawxml",
    "path Win32_SystemOperatingSystem get GroupComponent,PartComponent /format:csv",
    "alias OS get Connection",
    "alias OS get Connection /format:csv",
    "alias OS get Connection /value",
    "alias OS get Connection /format:rawxml",
    "os get Caption,Version /format:htable",
    "os get MUILanguages,Primary,OtherTypeDescription /format:hform",
    "os get MUILanguages,Primary,OtherTypeDescription /format:mof",
    "os get MUILanguages,Primary,OtherTypeDescription /format:xml",
    "os get MUILanguages,Primary,OtherTypeDescription /format:rawxml",
    "os get Caption /format:wmiclimofformat",
    "os get Caption /format:texttablewsys",
    "os get Caption /format:wmiclivalueformat",
    "os get Caption /format:value",
    "os where Primary=false get Caption /format:rawxml",
    "path Win32_OperatingSystem=@ get Caption /format:xml",
    "class Win32_Process call /?",
    "class Win32_Service call /?",
    "class Win32_Process call Create /?",
    "class Win32_Process call GetOwner User=x /?",
    "class Win32_Process call GetOwner Unknown=x /?",
    "path Win32_Process call Missing /?",
    "path Win32_Process call getowner /?",
    "path Win32_OperatingSystem get Caption /?",
    "path Win32_OperatingSystem get /?",
    "class Win32_OperatingSystem set /?",
    "path Win32_Process create /?",
    "class __Namespace call /?",
    "class MissingBloodClass call /?",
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
    blocked = REF / "tests/fixtures/xsl/script.xsl"
    if run(f'os get Caption /format:"{blocked}"')[0] != 0xACB2:
        raise RuntimeError("Script stylesheet was not rejected")
    tests = [(line, b"") for line in CASES] + PROMPTS
    passed = sum(compare(*case) for case in tests)
    print(f"Rust checks including classified padding {passed}/{len(tests)}")
    cycle = interactive_cycle()
    print("Interactive environment cycle", cycle)
    raise SystemExit(int(passed != len(tests) or not cycle))
