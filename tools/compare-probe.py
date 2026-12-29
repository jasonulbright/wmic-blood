import json,base64,re,sys
n=sys.argv[1]
a={r['id']:r for r in json.load(open(n+'-native.json',encoding='utf-8-sig'))}
b={r['id']:r for r in json.load(open(n+'-blood.json',encoding='utf-8-sig'))}
def norm(x): return re.sub(rb'ProcessId = \d+',b'ProcessId = N',base64.b64decode(x))
for k in a:
    same = a[k]['code']==b[k]['code'] and norm(a[k]['stdout'])==norm(b[k]['stdout']) and a[k]['stderr']==b[k]['stderr']
    print(k,'SAME' if same else 'DIFF', a[k]['code'], b[k]['code'], a[k]['line'][:70])
    if not same: print('   native:',norm(a[k]['stdout'])[:160],base64.b64decode(a[k]['stderr'])[:100]); print('   blood :',norm(b[k]['stdout'])[:160],base64.b64decode(b[k]['stderr'])[:100])
