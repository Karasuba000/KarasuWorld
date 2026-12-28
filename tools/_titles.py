import zipfile, glob, json
seen={}
for p in glob.glob('content/songs/**/*.karazip', recursive=True):
    if '_src' in p: continue
    try:
        with zipfile.ZipFile(p) as z:
            d=json.loads(z.read('manifest.json').decode('utf-8-sig'))
    except Exception as e:
        print('ERR',p,e); continue
    s=d.get('song', d)
    t=str(s.get('title','')); a=str(s.get('artist',''))
    if any('\u4e00' <= c <= '\u9fff' for c in t):
        seen[t]=(a,p)
for t,(a,p) in sorted(seen.items()):
    print(f'{t} | {a} | {p}')
print('COUNT',len(seen))
