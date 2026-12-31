import socket,threading,random,subprocess,sys,re,os
from botocore.auth import SigV4Auth,S3SigV4Auth
from botocore.awsrequest import AWSRequest
from botocore.credentials import Credentials
CURL=sys.argv[1]; random.seed(int(sys.argv[2])); N=int(sys.argv[3]); got=[]
S=socket.socket(); S.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); S.bind(('127.0.0.1',0)); S.listen(99); PORT=S.getsockname()[1]
def srv():
    while 1:
        c,_=S.accept(); c.settimeout(3); b=b''
        try:
            while b'\r\n\r\n' not in b:
                x=c.recv(65536)
                if not x: break
                b+=x
            h,_,body=b.partition(b'\r\n\r\n'); m=re.search(rb'(?i)\r\ncontent-length:\s*(\d+)',h)
            while m and len(body)<int(m[1]): body+=c.recv(65536)
            got.append((h,body)); c.sendall(b'HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')
        except Exception as e: got.append((b'ERR '+repr(e).encode(),b''))
        c.close()
threading.Thread(target=srv,daemon=True).start()
A=['a','b','B','-','_','.','~','%20','%2F','%2f','%41','%2B','+','=','&','&','=',':','@',',','!','*',"'",'(',')','$',';','%','é','/','%C3%A9','1','?','"','|','^','%7E','%00']
def rnd(n,al=A): return ''.join(random.choice(al) for _ in range(random.randint(0,n)))
HN=['X-Foo','x-foo','X-Foo-Bar','x-amz-meta-a','X-Amz-Meta-A','X-Amz-Meta-a-b','Content-Type','Accept','User-Agent','Cache-Control','x-a','x-a-b','x-a1','X_B','X-Amz-Security-Token','Content-MD5','Referer','Range','Host','Cookie']
HV=['a','b  c','  lead','trail  ','"q  q"','a,b','a\tb','a: b','x;y','','é','1']
cnt={}
from urllib.parse import quote,unquote_to_bytes as U
E=lambda b:quote(b,safe='-_.~')
def cq(q):
    o=[]
    for p in q.split('&'):
        if not p: continue
        k,_,v=p.partition('='); o.append(tuple(E(U(x.replace('+',' ').encode('latin1'))) for x in (k,v)))
    return '&'.join(k+'='+v for k,v in sorted(o))
def rep(k,*a):
    n=cnt[k]=cnt.get(k,0)+1
    if n<=6: print(k,*[repr(x) for x in a])
for t in range(N):
    svc=random.choice(['execute-api','s3','s3','es','lambda','s3express'])
    path='/'+rnd(random.choice([0,3,8])).replace('?','').replace('#',''); q=rnd(random.choice([0,4,10]))
    url=f'http://127.0.0.1:{PORT}{path}'+('?'+q if random.random()<.8 else '')
    cmd=[CURL,'-gsS','--max-time','5','--aws-sigv4',f'aws:amz:us-east-1:{svc}','-u','AK:SK',url]
    for _ in range(random.choice([0,0,1,2,4])):
        n=random.choice(HN); v=random.choice(HV); cmd+=['-H',random.choice([f'{n}: {v}',f'{n}:{v}',f'{n};' if v=='' else f'{n}: {v}'])]
    if random.random()<.3: cmd+=['--data-raw',rnd(6)] 
    if random.random()<.1: cmd+=['-X',random.choice(['PUT','DELETE','post'])]
    if random.random()<.1: cmd+=['--url-query',random.choice(['a=b c','x=é&','+q=%41','=z z','n'])]
    if random.random()<.1: cmd+=['-e','http://r/']
    if random.random()<.1: cmd+=['-b','a=b;  c=d']
    if random.random()<.1: cmd+=['-r','0-5']
    if random.random()<.1: cmd+=['--compressed']
    if random.random()<.08: cmd+=['-I']
    if random.random()<.1: cmd+=['--oauth2-bearer','tok']
    got.clear(); p=subprocess.run(cmd,capture_output=True)
    if p.returncode: rep('RC%d'%p.returncode,cmd[7:],p.stderr[:90]); continue
    h,body=got[-1]; L=h.decode('latin1').split('\r\n'); m,tgt,_=L[0].split(' ') if L[0].count(' ')==2 else ('','','')
    hd=[l.split(':',1) for l in L[1:]]; au=[v for k,v in hd if k.lower()=='authorization']
    if len(au)!=1: rep('NOAUTH',cmd[7:],L); continue
    mm=re.search(r'SignedHeaders=([^,]*), ?Signature=(\w+)',au[0]); 
    if not mm: rep('AUTHFMT',cmd[7:],au); continue
    sh=mm[1].split(';'); present={k.lower() for k,_ in hd}
    if set(sh)-present: rep('SIGNED-NOT-SENT',cmd[7:],sorted(set(sh)-present),L)
    if [x for x in present if x.startswith('x-amz-') and x not in sh]: rep('SENT-NOT-SIGNED',cmd[7:],L)
    try:
        C=(S3SigV4Auth if svc.startswith('s3') else SigV4Auth)(Credentials('AK','SK'),svc,'us-east-1')
        r=AWSRequest(method=m,url=f'http://127.0.0.1:{PORT}{tgt}',data=body)
        for k,v in hd:
            if k.lower() in sh: r.headers.add_header(k,v.strip(' \t').encode('latin1').decode('utf8'))
        r.context['timestamp']=[v.strip() for k,v in hd if k.lower()=='x-amz-date'][0]
        ph=[v.strip() for k,v in hd if k.lower()=='x-amz-content-sha256']
        
        pth,_,qq=tgt.partition('?')
        C.canonical_query_string=lambda rq:cq(qq)
        C._normalize_url_path=lambda p:quote(U(pth.encode('latin1')),safe='/-_.~') if svc.startswith('s3') else quote(pth.encode('latin1'),safe='/-_.~')
        C.payload=lambda rq,_p=C.payload: ph[0] if ph else _p(rq)
        cr=C.canonical_request(r); sig=C.signature(C.string_to_sign(r,cr),r)
    except Exception as e: rep('REFERR',cmd[7:],repr(e)[:150]); continue
    if sig!=mm[2]:
        tr=subprocess.run(cmd+['--trace-config','aws,http','-v'],capture_output=True).stderr.decode('latin1')
        i=tr.find('anonical request'); rep('SIG-'+svc[:2],cmd[7:],L[0],cr, tr[i:i+500] if i>0 else '')
    else: cnt['ok']=cnt.get('ok',0)+1
print(cnt)
