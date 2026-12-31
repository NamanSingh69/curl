import ctypes as C,random,re,sys,ipaddress,email.utils,calendar,datetime
L=C.CDLL(sys.argv[1]); random.seed(int(sys.argv[2]))
L.curl_url.restype=C.c_void_p; L.curl_url_set.argtypes=[C.c_void_p,C.c_int,C.c_char_p,C.c_uint]; L.curl_url_get.argtypes=[C.c_void_p,C.c_int,C.POINTER(C.c_void_p),C.c_uint]
L.curl_url_cleanup.argtypes=[C.c_void_p]; L.curl_free.argtypes=[C.c_void_p]; L.curl_getdate.restype=C.c_longlong; L.curl_getdate.argtypes=[C.c_char_p,C.c_void_p]
def get(h,p=0,f=0):
    o=C.c_void_p(); r=L.curl_url_get(h,p,C.byref(o),f)
    if r: return None,r
    s=C.string_at(o).decode('latin1'); L.curl_free(o); return s,0
def join(b,r):
    h=L.curl_url()
    e=L.curl_url_set(h,0,b.encode('latin1'),0)
    if e: L.curl_url_cleanup(h); return 'BASE',e
    e=L.curl_url_set(h,0,r.encode('latin1'),0)
    x=get(h) if not e else ('REL',e); L.curl_url_cleanup(h); return x
# RFC 3986 5.2 reference, written out
def split(u):
    m=re.match(r'^(([^:/?#]+):)?(//([^/?#]*))?([^?#]*)(\?([^#]*))?(#(.*))?$',u,re.S); return m[2],m[4],m[5],m[7],m[9]
def rds(p):
    o=''
    while p:
        if p.startswith('../'): p=p[3:]
        elif p.startswith('./'): p=p[2:]
        elif p.startswith('/./'): p=p[2:]
        elif p=='/.': p='/'
        elif p.startswith('/../'): p=p[3:]; o=o[:o.rfind('/')] if '/' in o else ''
        elif p=='/..': p='/'; o=o[:o.rfind('/')] if '/' in o else ''
        elif p in('.','..'): p=''
        else:
            i=p.find('/',1); i=len(p) if i<0 else i; o+=p[:i]; p=p[i:]
    return o
def ref(b,r):
    bs,ba,bp,bq,bf=split(b); s,a,p,q,f=split(r)
    if s: p=rds(p)
    else:
        s=bs
        if a is not None: p=rds(p)
        else:
            a=ba
            if p=='':
                p=bp; q=q if q is not None else bq
            elif p[0]=='/': p=rds(p)
            else: p=rds('/'+p if (ba is not None and bp=='') else bp[:bp.rfind('/')+1]+p)
    p=p or '/'
    return s+'://'+(a or '')+p+('?'+q if q is not None else '')+('#'+f if f is not None else '')
seen={}
def rep(k,*a):
    n=seen.get(k,0); seen[k]=n+1
    if n<14: print(k,*map(repr,a))
A=['a','b','.','..','/','/','?','#','%2e','%2E','%2f','c;d',':','x=1','&','','@','..b','é','%41']
def rnd(n): return ''.join(random.choice(A) for _ in range(random.randint(0,n)))
def norm(u): return re.sub('%2e','.',u,flags=re.I)
for _ in range(150000):
    b='http://h'+random.choice(['','/'+rnd(6)]); r=rnd(7)
    if r.startswith('//') or re.match(r'^[^/?#]*:',r): continue
    g,e=join(b,r)
    w=ref(b,r)
    if g in('BASE','REL'): rep('E%s%d'%(g,e),b,r); continue
    # curl treats %2e as dot: take the reference on decoded dots
    w2=ref(norm(b),norm(r))
    if g is None: rep('GET%d'%e,b,r); continue
    if g not in(w,w2) and norm(g)!=w2 : rep('JOIN',b,r,g,w2)
# idempotent: parse -> print -> parse
P=['http','https','ftp','file','ws','imap']; Hs=['h','H.x','1.2.3.4','0x7f.1','017.1','[::1]','[1:2::3:0:0]','[fe80::1%25eth0]','a.','u@h','u:p@h','u:@h',':p@h','@h','h:80','h:','h:0','h:00443','h:65535','%68','127.1','1.2.3','256','4294967295','4294967296','1.2.3.256','0x','08.1.1.1']
for _ in range(150000):
    u=random.choice(P)+'://'+random.choice(Hs)+random.choice(['','/'+rnd(6),'?'+rnd(4),'#'+rnd(3)])
    for fl in(0,1<<7,1<<3,1<<6):
        h=L.curl_url(); e=L.curl_url_set(h,0,u.encode('latin1'),fl)
        if e: L.curl_url_cleanup(h); continue
        g,e=get(h,0,random.choice([0,fl])); parts=[get(h,p)[0] for p in range(1,11)]; L.curl_url_cleanup(h)
        if g is None: rep('GETFAIL%d'%e,u,fl); continue
        h=L.curl_url(); e=L.curl_url_set(h,0,g.encode('latin1'),fl)
        if e: rep('REPARSE%d'%e,u,fl,g)
        else:
            g2,_x=get(h); p2=[get(h,p)[0] for p in range(1,11)]
            if parts!=p2 : rep('PARTS',u,fl,g,[(i+1,x,y) for i,(x,y) in enumerate(zip(parts,p2)) if x!=y])
        L.curl_url_cleanup(h)
# set part -> get part, and in the URL
for _ in range(100000):
    h=L.curl_url(); L.curl_url_set(h,0,b'http://h/p',0); d={}
    for p,n in((2,'user'),(3,'pw'),(7,'path'),(8,'query'),(9,'frag')):
        if random.random()<.5:
            v=''.join(random.choice(['a','/','?','#','%','%41',' ','+','&','=','@',':','é','..','~','[']) for _ in range(random.randint(0,5)))
            enc=random.choice([0,1<<7]); e=L.curl_url_set(h,p,v.encode('latin1'),enc)
            if not e: d[p]=(v,enc)
    g,e=get(h)
    a={p:get(h,p,1<<6)[0] for p in d}; q={p:get(h,p,0)[0] for p in d}
    for p,(v,enc) in d.items():
        if enc and p not in(7,) and v!='' and a[p]!=(v): 
            if not(p==8): rep('SETGET%d'%p,v,enc,a[p],q[p])
    if g:
        h2=L.curl_url(); e=L.curl_url_set(h2,0,g.encode('latin1'),0)
        if e: rep('SETREPARSE%d'%e,d,g)
        else:
            for p in d:
                x=get(h2,p)[0]
                if (x or '')!=(q[p] or '') : rep('SETROUND%d'%p,d[p],g,q[p],x)
        L.curl_url_cleanup(h2)
    L.curl_url_cleanup(h)
# dates
M=['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec']; D=['Mon','Tue','Wed','Thu','Fri','Sat','Sun']
for _ in range(300000):
    y=random.choice([1970,1999,2000,2024,2026,2038,2100,2400,random.randint(1583,9999)]); m=random.randint(1,12); d=random.randint(1,calendar.monthrange(y,m)[1]); hh,mi,ss=random.randint(0,23),random.randint(0,59),random.randint(0,59)
    dt=datetime.datetime(y,m,d,hh,mi,ss); T=calendar.timegm(dt.timetuple()); wd=D[dt.weekday()]; W=['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'][dt.weekday()]
    off=random.choice([None,0,-500,530,1400,-1200,-330,1245]); o='GMT' if off is None else '%+05d'%off
    s=random.choice([f'{wd}, {d:02d} {M[m-1]} {y:04d} {hh:02d}:{mi:02d}:{ss:02d} {o}',f'{d} {M[m-1]} {y:04d} {hh}:{mi:02d}:{ss:02d} {o}',f'{wd} {M[m-1]} {d:2d} {hh:02d}:{mi:02d}:{ss:02d} {y:04d}' ,f'{y:04d}{m:02d}{d:02d} {hh:02d}:{mi:02d}:{ss:02d} {o}',f'{M[m-1]} {d} {y:04d} {hh:02d}:{mi:02d} {o}',f'{W}, {d:02d}-{M[m-1]}-{y:04d} {hh:02d}:{mi:02d}:{ss:02d} {o}',f'{y:04d}-{m:02d}-{d:02d} {hh:02d}:{mi:02d}:{ss:02d} {o}'])
    w=T-(ss if re.search(r'\d:\d\d [G+-]',s) and s.count(':')==1 else 0)
    if s.endswith(o) and off: w-=(1 if off>0 else -1)*(abs(off)//100*3600+abs(off)%100*60)
    g=L.curl_getdate(s.encode(),None)
    if g!=w: rep('DATE',s,g,w)
print(seen)
