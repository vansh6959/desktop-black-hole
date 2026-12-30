# fetches Poly Haven (CC0) assets at a chosen resolution, each into its own folder, checking every file's md5
import json,sys,os,hashlib,urllib.request as u
from concurrent.futures import ThreadPoolExecutor as T
root=sys.argv[1]; H={'User-Agent':'generic-client/1.0'}
def g(x): return u.urlopen(u.Request(x,headers=H),timeout=60).read()
def one(a):
    try: return one0(a)
    except Exception as e: return a,'FAILED '+repr(e)[:120]
def one0(a):
    k,res=a.split(':')
    try:
        f=json.loads(g('https://api.polyhaven.com/files/'+k))
        if 'hdri' in f: h=f['hdri'][res]; h=h.get('hdr') or h['exr']; L=[(k+os.path.splitext(h['url'])[1],h)]
        else: b=f['blend'][res]['blend']; L=[(k+'.blend',b)]+list(b.get('include',{}).items())
    except Exception as e: return k,'no: '+repr(e)[:90]
    n=0
    for name,x in L:
        p=os.path.normpath(os.path.join(root,k,name))
        if not p.startswith(os.path.normpath(os.path.join(root,k))+os.sep): return k,'odd path '+name
        if not x['url'].startswith('https://dl.polyhaven.org/'): return k,'odd host '+x['url']
        os.makedirs(os.path.dirname(p),exist_ok=True)
        if not(os.path.exists(p) and os.path.getsize(p)==x['size']):
            d=g(x['url']); assert hashlib.md5(d).hexdigest()==x['md5'],name; open(p,'wb').write(d)
        n+=x['size']
    return k,round(n/1e6)
with T(6) as e: r=list(e.map(one,sys.argv[2:]))
print(r,'total MB',sum(v for _,v in r if isinstance(v,int)))
