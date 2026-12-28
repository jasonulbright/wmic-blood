"""Runs reference command lines through the installed WMIC.exe and through `wmicport.exe live`, and compares
stdout, stderr and exit status. Read-only commands only: anything that changes state, reaches another node,
waits for input or loops is skipped. Usage: python tools/diff-real-wmic.py [limit]"""
import base64, json, glob, os, re, subprocess, sys, socket, collections
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
exe = os.path.join(root, 'out', 'wmicport.exe'); assets = os.path.join(root, '.ref', 'wmic', 'assets')
real = r'C:\Windows\System32\wbem\WMIC.exe'; host = socket.gethostname().upper()
skip = re.compile(r'\b(call|set|create|delete|assoc)\b|/node|/record|/append|/every|/repeat|/interactive|/user|/password|/authority|/privileges|/trace|/failfast|/output|/aggregate|/translate|/implevel|/authlevel|@|>|\|', re.I)
cases = []
for f in sorted(glob.glob(os.path.join(root, '.ref', 'wmic', 'tests', 'fixtures', '*', 'capture.json'))):
    for c in json.load(open(f, encoding='utf-8'))['cases']:
        a = base64.b64decode(c['arguments_utf16_base64']).decode('utf-16') if c.get('arguments_utf16_base64') else ''
        if a and not skip.search(a): cases.append((os.path.basename(os.path.dirname(f)), c['id'], a))
# Read-only forms of call and assoc that the skip filter would drop.
for a in ('process where ProcessId=0 call GetOwner', 'process where ProcessId=4294967295 call GetOwner', 'class Win32_Process call GetOwner',
          'os call WmicCompatMissingMethod', 'os assoc', 'os assoc /resultclass:Win32_ComputerSystem', 'bios assoc /resultclass:Win32_ComputerSystem',
          'path Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem', 'environment where name="WmicBloodAbsent" delete', 'process where ProcessId=4294967295 call terminate'):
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
def norm(b): return re.sub(rb'STARTTIME="[^"]*"', b'STARTTIME="<t>"', b.replace(host.encode(), b'<h>').replace(host.lower().encode(), b'<h>'))
# Differences that come from this machine or from the unsupported Microsoft package, not from the port.
KNOWN = {
  'seealso-bare': 'real queries the live Msft_CliAlias class, which has no provider on this host (Invalid query); the capture host used the built-in fallback',
  'positional-and-where': 'same: no Msft_CliAlias provider on this host',
  'os-list-default': 'same: list views need the CLI provider', 'os-full': 'same', 'os-writeable': 'same',
  'boundary-1': 'console code-page best-fit conversion of full-width letters (not ported)',
  'os-default': 'volatile OS counters and clock', 'os-get-default': 'volatile OS counters and clock'}
# Real differences that are not explained yet. They stay visible in the tally.
OPEN = {'extra-os assoc': 'multi-class association: the real tool cuts the first associated row at 651 characters when later rows are longer; cause not found'}
tally = collections.Counter(); diffs = []
for n, (s, i, a) in enumerate(uniq[:limit]):
    ro, re_, rc = run('"%s" %s' % (real, a))
    bo, be, bc = run([exe, 'live', assets, a, host])
    ro, re_, bo, be = map(norm, (ro, re_, bo, be))
    if ro == bo and re_ == be and rc == bc: tally['exact'] += 1
    elif i in KNOWN: tally['known-environment'] += 1
    elif i in OPEN: tally['open-unexplained'] += 1
    elif rc == 44210 and b'Invalid XSL format' in re_: tally['real-lacks-xsl-file'] += 1
    elif bc == 0xB7D0 or b'not supported' in be.lower(): tally['port-unsupported'] += 1
    else:
        tally['different'] += 1; diffs.append((s, i, a, (ro, re_, rc), (bo, be, bc)))
print(dict(tally), 'of', min(limit, len(uniq)))
out = os.path.join(root, '.ref', 'diff-real-wmic.local.json')
json.dump([{'suite': s, 'id': i, 'args': a, 'real': [x.decode('latin1') if isinstance(x, bytes) else x for x in r], 'blood': [x.decode('latin1') if isinstance(x, bytes) else x for x in b]} for s, i, a, r, b in diffs], open(out, 'w'), indent=1)
for s, i, a, r, b in diffs[:25]: print('DIFF', s, i, repr(a)[:90], '| real rc', r[2], 'blood rc', b[2])
sys.exit(1 if tally['different'] else 0)
