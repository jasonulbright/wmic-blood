import json,base64,sys
name=sys.argv[1]; pyenc=sys.argv[2]
V='\u00e9\u00f8\u03a9\u00df\u00f1\u20ac\u65e5\U0001F600'
samples=[('latin','\u00e9\u00f8\u00df\u00f1'),('greek','\u03a9\u03b1\u03b2'),('cyr','\u041f\u0440\u0438\u0432\u0435\u0442'),('kana','\u3072\u3089\u304c\u306a\u30bd'),('han','\u6c49\u5b57\u6f22\u5b57'),('sym','\u20ac\u2026\u00a0\u2122'),('emoji','\U0001F600'),('mix',V)]
cases=[]
cases.append({'id':'val-csv','line':'environment where name="WmicEncTest" get VariableValue /format:"C:\\Replay\\sheets\\csv.xsl"'})
for n,t in samples:
    cases.append({'id':'err-'+n,'line':'a'+t+'b get'})
def stdin(text):
    return base64.b64encode(text.encode(pyenc,'replace')).decode()
for n,t in samples:
    cases.append({'id':'sh-'+n,'shell':True,'stdin':stdin(t+' get\r\nquit\r\n')})
cases.append({'id':'sh-utf8','shell':True,'stdin':base64.b64encode(V.encode('utf-8')+b' get\r\nquit\r\n').decode()})
cases.append({'id':'sh-bytes','shell':True,'stdin':base64.b64encode(bytes(range(0x80,0x100))+b' get\r\nquit\r\n').decode()})
cases.append({'id':'sh-dbcs-split','shell':True,'stdin':base64.b64encode(b'\x83\x5c\x83 get\r\nquit\r\n').decode()})
cases.append({'id':'sh-long','shell':True,'stdin':stdin('\u00e9'*3000+' get\r\nquit\r\n')})
cases.append({'id':'sh-eof-partial','shell':True,'stdin':stdin('\u00e9 get')})
cases.append({'id':'sh-lf-only','shell':True,'stdin':stdin('\u00e9 get\nquit\n')})
cases.append({'id':'sh-empty','shell':True,'stdin':base64.b64encode(b'\r\n\r\nquit\r\n').decode()})
json.dump(cases,open(name+'.json','w'),ensure_ascii=True)
print(name,len(cases))
