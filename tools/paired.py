"""Compare isolated same-guest Microsoft and Blood replays, retaining all differences."""
import base64
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / '.ref/paired'
NATIVE_HASH = '7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690'


def read(engine, group):
    path = WORK / f'{engine}-{group}.jsonl'
    binary = None
    if engine == 'blood':
        binary = hashlib.sha256((ROOT/'out/wmicport.exe').read_bytes()).hexdigest().upper()
    rows = {}
    for line in path.read_text(encoding='utf-8-sig').splitlines():
        d = json.loads(line)
        if engine == 'native' and 'binary' in d and d['binary'] != NATIVE_HASH:
            raise ValueError('Wrong native binary')
        if binary and d.get('binary') != binary:
            raise ValueError('Re-run guest comparison for the current binary: '+group)
        if d['id'] in rows:
            raise ValueError('duplicate result '+d['id'])
        rows[d['id']] = (d['code'] & 0xffffffff, base64.b64decode(d['stdout']),
                         base64.b64decode(d['stderr']), d['timeout'])
    return rows


def norm(data):
    pattern = rb'(STARTTIME="(?:<SPAN STYLE="color:black">)?)\d\d-\d\d-\d{4}T\d\d:\d\d:\d\d'
    return re.sub(pattern, rb'\1<t>', data, count=1)


def os_values(data):
    fields = data.split(b'\r\r\n')
    if len(fields) != 4 or fields[2:] != [b'', b'']:
        return data
    header, line = fields[:2]
    if len(header) != len(line):
        return data
    result = bytearray(line)
    columns = list(re.finditer(rb'\S+', header))
    for name, after in zip(columns, columns[1:]):
        if name[0] == b'LastBootUpTime':
            span = slice(name.start(), after.start())
            # WMI recomputes fractional boot time from uptime. Retain the full second.
            if re.fullmatch(rb'\d{14}\.\d{6}[-+]\d{3} +', line[span]):
                result[name.start()+15:name.start()+21] = b'000000'
        if name[0] not in {b'FreePhysicalMemory', b'FreeSpaceInPagingFiles', b'FreeVirtualMemory',
                           b'LocalDateTime', b'NumberOfProcesses', b'NumberOfUsers', b'SizeStoredInPagingFiles',
                           b'TotalVisibleMemorySize', b'TotalVirtualMemorySize'}:
            continue
        span = slice(name.start(), after.start())
        pattern = rb'\d{14}\.\d{6}[-+]\d{3} +' if name[0] == b'LocalDateTime' else rb'\d+ +'
        if re.fullmatch(pattern, line[span]):
            result[span] = b' ' * len(line[span])
    return header, bytes(result)


def vm_memory(data):
    # Hyper-V dynamic memory can change TotalPhysicalMemory between processes.
    return re.sub(rb'(x64-based PC  \d+  )\d+(  WMIC25TEST\\Administrator  )', rb'\1<memory>\2',data,count=1)


def classify(args, a, b):
    if a[3] or b[3]:
        return 'timeout'
    if a == b:
        return 'exact'
    if a[0] == b[0] and a[2] == b[2] and norm(a[1]) != a[1] and norm(b[1]) != b[1] and norm(a[1]) == norm(b[1]):
        return 'clock'
    if a[0] == b[0] == 0 and a[2] == b[2] == b'':
        if args in ('os','os get') and os_values(a[1]) == os_values(b[1]):
            return 'volatile'
        if ' assoc ' in args and vm_memory(a[1]) == vm_memory(b[1]):
            return 'vm-memory'
    if args.endswith(r'\script.xsl"') and a[:3] == (0,b'script-ok\r\r\n',b'') and b[:3] == (
            44210,b'',b'Invalid XSL format (or) file name.\r\r\n'):
        return 'script-disabled'
    return 'different'


def compare(group):
    expected = '26200.6584 ' + NATIVE_HASH
    if (WORK/'build.txt').read_text(encoding='utf-8-sig').strip() != expected:
        raise ValueError('Unexpected native WMIC build')
    if hashlib.sha256((WORK/'plan.json').read_bytes()).hexdigest() != '9d9c4b74dfdb6d056f7f2940eb99e67e75f79737c659c10802bdf94657b037e2':
        raise ValueError('Unexpected guest plan')
    cases = {c['id']:c for c in json.loads((WORK/'plan.json').read_text()) if c['group']==group}
    native, blood = read('native',group), read('blood',group)
    if cases.keys() != native.keys() or cases.keys() != blood.keys():
        raise ValueError('Incomplete or stale replay')
    rows = []
    for key, case in cases.items():
        a, b = native[key], blood[key]
        kind = classify(case['args'], a, b)
        rows.append(dict(id=key, result=kind, differences=[k for k,x,y in zip(
            ['status','stdout','stderr','timeout'],a,b) if x!=y]))
    print(group, len(rows), Counter(r['result'] for r in rows))
    (ROOT/'out'/f'{group}-audit.json').write_text(json.dumps(rows,indent=1))
    return rows


if __name__ == '__main__':
    rows = []
    for group in sys.argv[1:] or ('provider','shell'):
        rows.extend(compare(group))
    if any(row['result'] in ('different','timeout') for row in rows):
        raise SystemExit('Inspect out/*-audit.json for unexpected differences')
