"""Build the isolated guest replay plan from the pinned Microsoft fixtures."""
import base64
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / '.ref/wmic/tests/fixtures'
WORK = ROOT / '.ref/paired'


def build():
    rows = {(d['suite'], d['id']): d['result'] for d in json.loads((ROOT/'out/inventory.json').read_text())}
    result = []
    for f in sorted(FIXTURES.glob('*/capture.json')):
        suite = f.parent.name
        controls = json.loads((FIXTURES/(suite.removesuffix('-reference')+'-cases.json')).read_text(encoding='utf-8-sig'))
        inputs = {x['id']: x.get('stdin_base64','') for x in controls['cases']}
        capture = json.loads(f.read_text(encoding='utf-8-sig'))
        for c in capture['cases']:
            key = c['id']
            group = rows[suite,key]
            if group not in ('provider','shell'):
                continue
            args = base64.b64decode(c['arguments_utf16_base64']).decode('utf-16-le')
            args = args.replace(capture['profile']['computer'], 'WMIC25TEST').replace('192.168.2.107','127.0.0.1')
            args = re.sub(r'\\\\Mac\\[^"]+\\(parameters|script)\.xsl',
                          lambda m: 'C:\\Replay\\'+m[1]+'.xsl', args, flags=re.I)
            result.append(dict(id=suite+'/'+key,group=group,args=args,stdin=inputs.get(key) or ''))
    result.sort(key=lambda x:x['group'])
    payload=json.dumps(result,ensure_ascii=True,separators=(',',':')).encode()
    digest=hashlib.sha256(payload).hexdigest()
    if digest != '9d9c4b74dfdb6d056f7f2940eb99e67e75f79737c659c10802bdf94657b037e2':
        raise ValueError('Unexpected replay plan '+digest)
    WORK.mkdir(exist_ok=True)
    (WORK/'plan.json').write_bytes(payload)


if __name__ == '__main__':
    build()
