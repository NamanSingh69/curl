# independent model of vf_il, checked against the built program
import subprocess, sys, itertools, random
random.seed(1)
FM={'gray':[(1,0,0)],'yuv420p':[(1,0,0),(1,1,1),(1,1,1)],'yuv422p':[(1,0,0),(1,1,0),(1,1,0)],'yuv444p':[(1,0,0)]*3,'yuv420p10le':[(2,0,0),(2,1,1),(2,1,1)],'yuva420p':[(1,0,0),(1,1,1),(1,1,1),(1,0,0)],'rgb24':[(3,0,0)],'rgba':None,'nv12':[(1,0,0),(2,1,1)],'gbrap':[(1,0,0)]*4}
FM.pop('rgba')
def order(h,mode,swap):
    f=[list(range(0,h,2)),list(range(1,h,2))]
    if swap: f.reverse()
    fl=f[0]+f[1]                       # fl[i]: source line at place i when split
    if mode=='d': return fl
    if mode=='i':
        o=[0]*h
        for i,l in enumerate(fl): o[l]=i
        return o
    o=list(range(h))
    if swap:
        for i in range(0,h-1,2): o[i],o[i+1]=i+1,i
    return o
bad=tot=0; fails={}
for fmt,pl in FM.items():
  for w,h in [(38,24),(38,25),(38,26),(37,27),(720,486),(5,3),(4,2),(4,1)]:
    for mode,swap in itertools.product(['none','d','i'],[0,1]):
      data=random.randbytes(0); planes=[]
      for b,sx,sy in pl:
        pw=-(-w>>sx)*b; ph=-(-h>>sy)
        pw=(-((-w)>>sx))*b; ph=-((-h)>>sy); rows=[random.randbytes(pw) for _ in range(ph)]
        if fmt.endswith('10le'): rows=[bytes(v&3 if i&1 else v for i,v in enumerate(r)) for r in rows]
        planes.append(rows); data+=b''.join(rows)
      exp=b''.join(b''.join(rows[j] for j in order(len(rows),mode,swap)) for rows in planes)
      f=f'il=l={mode}:c={mode}:a={mode}:ls={swap}:cs={swap}:as={swap}'
      p=subprocess.run([sys.argv[1],'-v','error','-f','rawvideo','-pix_fmt',fmt,'-s',f'{w}x{h}','-i','-','-vf',f,'-f','rawvideo','-'],input=data,capture_output=True)
      tot+=1
      if p.stdout!=exp or p.returncode or p.stderr:
        bad+=1; fails.setdefault((w,h),[]).append(f'{fmt}/{mode}/{swap}:{sum(x!=y for x,y in zip(p.stdout,exp))}'); 
        if p.stderr and len(fails)<3: print(p.stderr[-400:])
print('cases',tot,'wrong',bad)
for k,v in fails.items(): print(k,len(v),v[:6])
