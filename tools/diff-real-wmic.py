"""Runs reference command lines through the installed WMIC.exe and through `wmicport.exe live`, and compares
stdout, stderr and exit status. Read-only commands only: anything that changes state, reaches another node,
waits for input or loops is skipped. Usage: python tools/diff-real-wmic.py [limit]"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import base64, json, glob, os, re, subprocess, sys, socket, collections
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
exe = os.path.join(root, 'out', 'wmicport.exe'); assets = os.path.join(root, '.ref', 'wmic', 'assets')
real = r'C:\Windows\System32\wbem\WMIC.exe'; host = socket.gethostname().upper()
skip = re.compile(r'\b(call|set|create|delete|assoc)\b|/node|/record|/append|/every|/repeat|/interactive|/user|/password|/authority|/privileges|/trace|/failfast|/output|/aggregate|/translate|/implevel|/authlevel|@|>|\|', re.I)
cases = []
invalid_formats = set()
for f in sorted(glob.glob(os.path.join(root, '.ref', 'wmic', 'tests', 'fixtures', '*', 'capture.json'))):
    for c in json.load(open(f, encoding='utf-8'))['cases']:
        a = base64.b64decode(c['arguments_utf16_base64']).decode('utf-16') if c.get('arguments_utf16_base64') else ''
        if c['exit_status'] == 44210:
            invalid_formats.add(a)
        if a and not skip.search(a): cases.append((os.path.basename(os.path.dirname(f)), c['id'], a))
# Read-only forms of call and assoc that the skip filter would drop.
for a in ('process where ProcessId=0 call GetOwner', 'process where ProcessId=4294967295 call GetOwner', 'class Win32_Process call GetOwner',
          'os call WmicCompatMissingMethod', 'os assoc', 'os assoc /resultclass:Win32_ComputerSystem', 'bios assoc /resultclass:Win32_ComputerSystem',
          'path Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem', 'environment where "Name=\'WmicBloodAbsent\' AND Name<>\'WmicBloodAbsent\'" delete', 'process where ProcessId=4294967295 call terminate'):
    cases.append(('extra', 'extra-' + a[:30], a))
seen = set(); uniq = []
for s, i, a in cases:
    if a not in seen: seen.add(a); uniq.append((s, i, a))
limit = int(sys.argv[1]) if len(sys.argv) > 1 else len(uniq)
def run(cmd, **k):
    try:
        p = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, timeout=30, **k)
        return p.stdout, p.stderr, p.returncode & 0xFFFFFFFF
    except subprocess.TimeoutExpired:
        return b'TIMEOUT', b'', -1
def norm(data):
    pattern = rb'(STARTTIME="(?:<SPAN STYLE="color:black">)?)\d\d-\d\d-\d{4}T\d\d:\d\d:\d\d'
    return re.sub(pattern, rb'\1<t>', data, count=1)

def stable_os(data):
    # Only replace numeric values inside specific fixed-width columns.
    parts = data.split(b'\r\r\n')
    if len(parts) != 4 or parts[2:] != [b'', b'']:
        return None
    header, row = parts[:2]
    fields = list(re.finditer(rb'\S+', header))
    if not fields or len(header) != len(row):
        return None
    stable = bytearray(row)
    for col, after in zip(fields, fields[1:]):
        if col[0] not in (b'FreePhysicalMemory', b'FreeVirtualMemory', b'FreeSpaceInPagingFiles',
                          b'LocalDateTime', b'NumberOfProcesses', b'NumberOfUsers', b'SizeStoredInPagingFiles'):
            continue
        span = slice(col.start(), after.start())
        pattern = rb'\d{14}\.\d{6}[-+]\d{3} +' if col[0] == b'LocalDateTime' else rb'\d+ +'
        if re.fullmatch(pattern, row[span]):
            stable[span] = b' ' * len(row[span])
    return header, stable

def classify(a, r, b, mode):
    if -1 in (r[2], b[2]):
        return 'timeout'
    if a in invalid_formats and r == b == (b'', b'Invalid XSL format (or) file name.\r\r\n', 44210):
        return 'captured-rejection'
    if mode == 'stylesheet' and r[2] == 44210 and b'Invalid XSL format' in r[1]:
        return 'different'
    if r == b:
        return 'exact'
    if r[1:] == b[1:]:
        if norm(r[0]) == norm(b[0]):
            return 'timestamp'
        if mode == 'stylesheet' and a.lower().endswith('/format:xml'):
            echo = a.encode() + b'.xsl<SPAN'
            if norm(r[0]).replace(echo, a.encode() + b'<SPAN', 1) == norm(b[0]):
                return 'xml-echo'
        if a in ('os','os get') and stable_os(r[0]) is not None and stable_os(r[0]) == stable_os(b[0]):
            return 'volatile'
    if a.endswith(r'\script.xsl"') and r == (b'script-ok\r\r\n', b'', 0) and b == (
            b'', b'Invalid XSL format (or) file name.\r\r\n', 44210):
        return 'script-disabled'
    if r[2] == 44210 and b'Invalid XSL format' in r[1] and not (xsl / 'mof.xsl').exists():
        return 'missing-sheets'
    return 'different'

xsl = Path(root, '.ref', 'ms-xsl')
fixtures = Path(root, '.ref', 'wmic', 'tests', 'fixtures', 'xsl')
# Never contact the capture machine. Resolve the two test stylesheets locally.
def localize(a):
    return re.sub(r'\\\\mac\\[^"]+\\(parameters|script)\.xsl',
                  lambda m: str(fixtures / (m[1] + '.xsl')), a, flags=re.I)

def explicit(a):
    def resolve(m):
        name = m[2].lower().removesuffix('-sortby') + '.xsl'
        return m[1] + name if (xsl / name).is_file() else m[0]
    return re.sub(r'(/format:"?|,)(htable-sortby|htable|csv|mof|hform|xml)(?=["\s,:]|$)', resolve, a, flags=re.I)

def native_conflict(suite, case_id, args, real_result, port_result):
    """Only accept the two measured host differences, including exact stream layout."""
    key = suite + '/' + case_id
    if key == 'path-method-reference/class-schema-bad-namespace' and args == (
            r'/namespace:\root\WmicCompatMissingNamespace class Win32_Process get'):
        error = b'ERROR:\r\r\nDescription = Invalid namespace\r\r\n'
        code = 0x8004100E
        return real_result == (b'', error, code) and port_result == (
            b'\r\r\n', b'Node - ' + host.encode() + b'\r\r\n' + error, code)
    if key == 'rea-25-reference/p19-02' and args == 'os get Caption /format:ＣＳＶ':
        # The DLC rejects the wide name even with .xsl. Check the local payload
        # independently against its explicit ASCII stylesheet.
        if real_result == (b'', b'Invalid XSL format (or) file name.\r\r\n', 44210) and port_result[2] == 0:
            return port_result == run('"%s" os get Caption /format:csv.xsl' % real, cwd=xsl)
    return False


def compare(case):
    s, i, original = case
    a = localize(original)
    if re.search(r'\bclass \w+ get$', a, re.I) and not (xsl / 'mof.xsl').exists():
        return dict(suite=s, id=i, args=original, mode='direct', kind='missing-sheets', real=(b'', b'', None), blood=(b'', b'', None))
    r = run('"%s" %s' % (real, a))
    b = run([exe, 'live', assets, a, host, str(xsl)])
    mode = 'local-fixture' if a != original else 'direct'
    if a not in invalid_formats and r[2] == 44210 and b'Invalid XSL format' in r[1] and xsl.is_dir():
        alternate = explicit(a)
        if re.search(r'\bclass \w+ get$', a, re.I) and (xsl / 'mof.xsl').is_file():
            alternate = a + ' /format:mof.xsl'
        if alternate != a:
            mode = 'stylesheet'
            r = run('"%s" %s' % (real, alternate), cwd=xsl)
    kind = classify(a, r, b, mode)
    if kind == 'different' and native_conflict(s, i, a, r, b):
        kind = 'native-25H2-conflict'
    return dict(suite=s, id=i, args=original, mode=mode, kind=kind, real=r, blood=b)

with ThreadPoolExecutor(max_workers=4) as pool:
    results = list(pool.map(compare, uniq[:limit]))
print(collections.Counter((d['mode'],d['kind']) for d in results), 'of', len(results))
diffs = [d for d in results if d['kind'] not in ('exact','timestamp','xml-echo','captured-rejection')]
out = Path(root, '.ref', 'diff-real-wmic.local.json')
out.write_text(json.dumps(diffs, default=lambda v: v.decode('latin1'), indent=1))
for d in diffs[:15]: print(d['kind'], d['suite'], d['id'], d['real'][2], d['blood'][2])
sys.exit(int(any(d['kind'] in ('timeout','different') for d in diffs)))
