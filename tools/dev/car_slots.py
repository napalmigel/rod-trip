"""Every slot of a stock car's version and what the game lets you put there, from the game's own files (read only, no game needed):
  python tools/dev/car_slots.py pessima LX_M"""
import collections
import os
import re
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import two_games  # noqa: E402

G = f'{two_games.game()}/content/vehicles/'
TOK=re.compile(r'//[^\n]*|/\*.*?\*/|"((?:[^"\\]|\\.)*)"|([{}\[\]:])|([-+]?[\d.]+(?:[eE][-+]?\d+)?|true|false|null)|[\s,]+',re.S)
def parse(t):
    toks=[]; i=0
    while i<len(t):
        m=TOK.match(t,i)
        if not m: i+=1; continue
        i=m.end()
        if m.group(1) is not None: toks.append(('s',m.group(1)))
        elif m.group(2): toks.append(('p',m.group(2)))
        elif m.group(3): toks.append(('v',m.group(3)))
    p=0
    def val():
        nonlocal p
        k,v=toks[p]; p+=1
        if k=='s': return v
        if k=='v':
            try: return float(v)
            except: return v=='true'
        if v=='{':
            o={}
            while p<len(toks) and toks[p]!=('p','}'):
                key=toks[p][1]; p+=1
                if p<len(toks) and toks[p]==('p',':'): p+=1
                o[key]=val()
            p+=1; return o
        if v=='[':
            a=[]
            while p<len(toks) and toks[p]!=('p',']'): a.append(val())
            p+=1; return a
        return None
    return val()
def load(model):
    parts={}
    for z in (model,'common'):
        zf=zipfile.ZipFile(G+z+'.zip')
        for n in zf.namelist():
            if n.endswith('.jbeam') and (n.startswith(f'vehicles/{z}/')):
                try: d=parse(zf.read(n).decode('utf-8','replace'))
                except Exception as e: print('!',n,e); continue
                for k,v in (d or {}).items():
                    if isinstance(v,dict) and k not in parts: parts[k]=v
    zf=zipfile.ZipFile(G+model+'.zip')
    pcs={n.split('/')[-1][:-3]:parse(zf.read(n).decode('utf-8','replace')) for n in zf.namelist() if n.endswith('.pc')}
    return parts,pcs
def types(p):
    s=p.get('slotType'); return s if isinstance(s,list) else [s]
def slots(p):
    out=[]
    for key in ('slots','slots2'):
        rows=p.get(key)
        if not rows: continue
        head=rows[0]
        for r in rows[1:]:
            if not isinstance(r,list): continue
            if key=='slots': 
                out.append((r[0],[r[0]],r[1] if len(r)>1 else '',r[2] if len(r)>2 else ''))
            else:
                d=dict(zip(head,r)); out.append((d.get('name') or d['type'],d.get('allowTypes') or [],d.get('default') or '',d.get('description') or ''))
    return out
def tree(parts,pc,model):
    chosen=pc.get('parts') or {}
    by=collections.defaultdict(list)
    for k,p in parts.items():
        for t in types(p): by[t].append(k)
    rows=[]
    def walk(name,path,inside,depth):
        for sid,allow,default,desc in slots(parts.get(name) or {}):
            opts=sorted({k for t in allow for k in by.get(t,[])})
            c=chosen.get(sid,default)
            if c not in parts: c=''
            rows.append(dict(slot=sid,path=path+sid+'/',part=c,opts=opts,desc=desc,inside=inside,depth=depth))
            if c and depth<14: walk(c,path+sid+'/',inside+[sid],depth+1)
    root=pc.get('mainPartName') or next((k for k,p in parts.items() if 'main' in types(p) and k==model),model)
    walk(root,'/',[],0)
    return rows
if __name__=='__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    model,cfg=sys.argv[1],sys.argv[2]
    parts,pcs=load(model)
    print(sorted(pcs))
    rows=tree(parts,pcs[cfg],model)
    for r in rows: 
        n=lambda k:(parts[k].get('information') or {}).get('name',k)
        v=(parts.get(r['part'],{}).get('information') or {}).get('value')
        print('  '*r['depth']+r['slot'],'|',r['desc'],'|',(n(r['part']) if r['part'] else '-'),'|',len(r['opts']),'opts |',v)
    print(len(rows),'slots',sum(1 for r in rows if r['part']),'filled',sum(len(r['opts']) for r in rows),'options')
