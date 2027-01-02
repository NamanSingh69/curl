import subprocess, sys, collections, os, struct
FF = os.path.abspath(sys.argv[1]); WHAT = sys.argv[2]; REP = int(sys.argv[3]) if len(sys.argv) > 3 else 8
def run(a, to=120, stdin=None):
    try: p = subprocess.run([FF, '-nostdin', '-y', '-v', 'error'] + a, capture_output=True, timeout=to)
    except subprocess.TimeoutExpired: return 'TIMEOUT', b'', ''
    return p.returncode, p.stdout, p.stderr.decode('utf8', 'replace')
def san(e): return [l for l in e.splitlines() if 'runtime error' in l or 'Sanitizer' in l][:3]
def must(a):
    r = run(a)
    if r[0]: print('SETUP FAILED', a, r[2][-300:])
def frames(out): return [l.split(b',')[-1].strip().decode() for l in out.splitlines() if l and not l.startswith(b'#')]
if WHAT == 'pack':
    S = 'testsrc2=s=64x48:r=25'
    for n in (1, 5, 10, 20): must(['-f','lavfi','-i',f'{S},noise=alls=20:all_seed=1','-frames:v',str(n),'-pix_fmt','yuv420p',f'L{n}.y4m'])
    for n in (1, 5, 10, 20): must(['-f','lavfi','-i',f'{S},negate','-frames:v',str(n),'-pix_fmt','yuv420p',f'R{n}.y4m'])
    for x in 'LR': must(['-i',f'{x}20.y4m','-c:v','mpeg4','-bf','2','-q:v','2',f'{x}20.mkv'])
    must(['-i','L20.y4m','-i','R20.y4m','-lavfi','hstack','-c:v','ffv1','SBS20.mkv'])
    must(['-i','L20.y4m','-f','lavfi','-i','sine=d=0.8','-c:v','ffv1','-c:a','pcm_s16le','LA20.mkv'])
    must(['-i','L5.y4m','-vf','scale=96x64','-pix_fmt','yuv420p','big.y4m'])
    for n,f in (('m1.ts','L10.y4m'),('m2.ts','big.y4m')): must(['-i',f,'-c:v','mpeg2video','-q:v','2',n])
    open('mix.ts','wb').write(open('m1.ts','rb').read()+open('m2.ts','rb').read())
    F = '-filter_complex'; O = ['-f','framemd5','-']; ALT = '[0:v]crop=iw/2:ih:0:0[l];[0:v]crop=iw/2:ih:iw/2:0[r];[l][r]framepack='
    C = [
     ('two y4m files, N=20', 20, ['-i','L20.y4m','-i','R20.y4m',F,'framepack=sbs']),
     ('two y4m files, N=1', 1, ['-i','L1.y4m','-i','R1.y4m',F,'framepack=sbs']),
     ('same file twice, N=20', 20, ['-i','L20.y4m','-i','L20.y4m',F,'framepack=tab']),
     ('two mpeg4/mkv files N=20', 20, ['-i','L20.mkv','-i','R20.mkv',F,'framepack=lines']),
     ('one file + split, N=20', 20, ['-i','L20.y4m',F,'split[a][b];[a][b]framepack=sbs']),
     ('sbs file, 2 crops, tab N=20', 20, ['-i','SBS20.mkv',F,ALT+'tab']),
     ('frameseq two files (2N=40)', 40, ['-i','L20.y4m','-i','R20.y4m',F,'framepack=frameseq']),
     ('frameseq split (2N=40)', 40, ['-i','L20.y4m',F,'split,framepack=frameseq']),
     ('lavfi sources in graph N=20', 20, [F,f'{S}:d=0.8[a];{S}:d=0.8,negate[b];[a][b]framepack=sbs']),
     ('L=20 R=5 (min 5)', 5, ['-i','L20.y4m','-i','R5.y4m',F,'framepack']),
     ('L=5 R=20 (min 5)', 5, ['-i','L5.y4m','-i','R20.y4m',F,'framepack']),
     ('L=20 R=5 -shortest+audio', 5, ['-i','LA20.mkv','-i','R5.y4m',F,'[0:v]settb=1/25[a];[1:v]settb=1/25[b];[a][b]framepack[v]','-map','[v]','-map','0:a','-shortest']),
     ('L=20 R=20 -shortest+audio', 20, ['-i','LA20.mkv','-i','R20.y4m',F,'[0:v]settb=1/25[a];[1:v]settb=1/25[b];[a][b]framepack[v]','-map','[v]','-map','0:a','-shortest']),
     ('L infinite, R=5', 5, [F,f'{S}[a];movie=R5.y4m[b];[a][b]framepack']),
     ('L=5, R infinite', 5, [F,f'movie=L5.y4m[a];{S}[b];[a][b]framepack']),
     ('L empty', 0, ['-i','L20.y4m','-i','R20.y4m',F,'[0]select=0[a];[a][1]framepack']),
     ('R empty', 0, ['-i','L20.y4m','-i','R20.y4m',F,'[1]select=0[b];[0][b]framepack']),
     ('both empty', 0, ['-i','L20.y4m','-i','R20.y4m',F,'[0]select=0[a];[1]select=0[b];[a][b]framepack']),
     ('R delayed by tpad 5: L=20', 20, ['-i','L20.y4m','-i','R20.y4m',F,'[1]tpad=5[b];[0][b]framepack']),
     ('R through reverse (all at EOF)', 20, ['-i','L20.y4m','-i','R20.y4m',F,'[1]reverse[b];[0][b]framepack']),
     ('L through reverse', 20, ['-i','L20.y4m','-i','R20.y4m',F,'[0]reverse[a];[a][1]framepack']),
     ('-ss on both 0.4', 10, ['-ss','0.4','-i','L20.y4m','-ss','0.4','-i','R20.y4m',F,'framepack']),
     ('-ss 0.4 on R only', 10, ['-i','L20.y4m','-ss','0.4','-i','R20.y4m',F,'framepack']),
     ('L changes size at 10 of 15, R=20', None, ['-i','mix.ts','-i','R20.y4m',F,'[0]settb=1/25[a];[1]settb=1/25[b];[a][b]framepack']),
     ('same, scaled to one size', None, ['-i','mix.ts','-i','R20.y4m',F,'[0]scale=64:48,settb=1/25[a];[1]settb=1/25[b];[a][b]framepack']),
     ('both change size', None, ['-i','mix.ts','-i','mix.ts',F,'framepack']),
     ('both change, scaled', None, ['-i','mix.ts','-i','mix.ts',F,'[0]scale=64:48[a];[1]scale=64:48[b];[a][b]framepack']),
     ('GRAPH R fps=25, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]fps=25[c];[a][c]framepack']),
     ('GRAPH R fps=25, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]fps=25[c];[a][c]framepack']),
     ('GRAPH R reverse, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]reverse[c];[a][c]framepack']),
     ('GRAPH R reverse, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]reverse[c];[a][c]framepack']),
     ('GRAPH R yadif, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]yadif[c];[a][c]framepack']),
     ('GRAPH R yadif, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]yadif[c];[a][c]framepack']),
     ('GRAPH R bwdif, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]bwdif[c];[a][c]framepack']),
     ('GRAPH R bwdif, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]bwdif[c];[a][c]framepack']),
     ('GRAPH R tpad=0, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]tpad=0[c];[a][c]framepack']),
     ('GRAPH R tpad=0, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]tpad=0[c];[a][c]framepack']),
     ('GRAPH R thumbnail=1, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]thumbnail=1[c];[a][c]framepack']),
     ('GRAPH R thumbnail=1, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]thumbnail=1[c];[a][c]framepack']),
     ('GRAPH R null, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[b]null[c];[a][c]framepack']),
     ('GRAPH R null, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[b]null[c];[a][c]framepack']),
     ('GRAPH L fps=25, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]fps=25[c];[c][b]framepack']),
     ('GRAPH L fps=25, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]fps=25[c];[c][b]framepack']),
     ('GRAPH L reverse, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]reverse[c];[c][b]framepack']),
     ('GRAPH L reverse, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]reverse[c];[c][b]framepack']),
     ('GRAPH L yadif, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]yadif[c];[c][b]framepack']),
     ('GRAPH L yadif, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]yadif[c];[c][b]framepack']),
     ('GRAPH L bwdif, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]bwdif[c];[c][b]framepack']),
     ('GRAPH L bwdif, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]bwdif[c];[c][b]framepack']),
     ('GRAPH L tpad=0, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]tpad=0[c];[c][b]framepack']),
     ('GRAPH L tpad=0, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]tpad=0[c];[c][b]framepack']),
     ('GRAPH L thumbnail=1, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]thumbnail=1[c];[c][b]framepack']),
     ('GRAPH L thumbnail=1, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]thumbnail=1[c];[c][b]framepack']),
     ('GRAPH L null, N=1', 1, [F,'testsrc2=s=64x48:r=25:d=0.04,format=yuv420p,split[a][b];[a]null[c];[c][b]framepack']),
     ('GRAPH L null, N=10', 10, [F,'testsrc2=s=64x48:r=25:d=0.4,format=yuv420p,split[a][b];[a]null[c];[c][b]framepack']),
     ('-t 0.2 output', 5, ['-i','L20.y4m','-i','R20.y4m',F,'framepack','-t','0.2']),
     ('chain of two framepacks', 20, ['-i','L20.y4m','-i','R20.y4m',F,'[0]split[a][b];[1]split[c][d];[a][c]framepack=sbs[x];[b][d]framepack=sbs[y];[x][y]framepack=tab']),
    ]
    for name, exp, a in C:
        cnt = collections.Counter(); sig = set(); errs = []
        for _ in range(REP):
            rc, out, err = run(a + O, 60); fr = frames(out) if 'audio' not in name else [l for l in out.splitlines() if l.startswith(b'0,')]
            cnt[f'{len(fr)}' + (f' rc={rc}' if rc else '')] += 1; sig.add(tuple(fr)); errs += san(err)
        ok = '' if exp is None else ('OK ' if set(cnt) == {str(exp)} else 'BAD')
        print(f'{ok:4}{name:36} expect {exp} got {dict(cnt)} distinct={len(sig)} {errs[:2] or ""}')
    for m, ref in (('sbs','hstack'),('tab','vstack')):
        a = frames(run(['-i','L20.y4m','-i','R20.y4m',F,f'framepack={m}']+O)[1]); b = frames(run(['-i','L20.y4m','-i','R20.y4m',F,ref]+O)[1])
        print(f'content {m} vs {ref}: frames {len(a)}/{len(b)} common prefix equal {a==b[:len(a)]} all equal {a==b}')
else:
    BIG = WHAT == 'colorbig'; HALF = {}
    srcs = [('testsrc2','testsrc2=s=1280x720'),('smptebars','smptebars=s=1280x720'),('mandelbrot','mandelbrot=s=1280x720,setsar=1')]
    cases = [(n, s, 1280, 720, p) for n, s in srcs for p in ('yuv420p','yuv420p10le')]
    cases += [('pal','smptebars=s=720x576',720,576,'yuv422p'),('odd','testsrc2=s=351x287',351,287,'yuv420p'),('odd','testsrc2=s=351x287',351,287,'yuv444p16le'),
              ('tiny','testsrc2=s=33x5',33,5,'yuv420p'),('onerow','testsrc2=s=32x1',32,1,'yuv420p'),('onecol','testsrc2=s=1x31',1,31,'yuv420p'),('alpha','testsrc2=s=320x242',320,242,'yuva420p')]
    V = 'color=blue:s={0}x{1},drawbox=0:0:{0}:{2}:orange:fill'
    cases += [('halves', V.format(w, h, h // 2), w, h, p) for w, h in ((480,270),(1280,534),(1920,1080),(720,486),(64,10)) for p in ('yuv420p','yuv420p10le')]
    cases += [('noise','color=gray:s=480x270,noise=alls=100:all_seed=3',480,270,'yuv420p'),('mandel','mandelbrot=s=1920x1080,setsar=1',1920,1080,'yuv420p')]
    if BIG: cases = [(n, s, w, h, p) for n, s, w, h in (('8k bars','smptebars=s=7680x4320',7680,4320),('8k testsrc2','testsrc2=s=7680x4320',7680,4320),('8k orange','color=orange:s=7680x4320',7680,4320)) for p in ('yuv444p','yuv422p','yuv420p')] + [('4k blue','color=blue:s=3840x2160',3840,2160,'yuv444p')]
    for n, s, w, h, p in cases:
        must(['-f','lavfi','-i',s,'-vf',f'format=yuv444p,scale={w}:{h}','-frames:v','1','-pix_fmt',p,'-f','rawvideo','in.raw'])
        d = open('in.raw','rb').read(); bps = 1; mx = 255
        if p.endswith('le'): bps = 2; mx = 1023 if '10le' in p else 65535
        cw = w if '444' in p else (w + 1) // 2; ch = (h + 1) // 2 if '420' in p else h; c = cw * ch * bps
        import array
        def plane(buf, i):
            o = w * h * bps + i * c; a = array.array('H' if bps == 2 else 'B'); a.frombytes(buf[o:o + c]); return a
        U, V = plane(d, 0), plane(d, 1); q = lambda x: repr(-(x / mx - .5))
        par = {'minmax': (q(min(U)), q(max(U)), q(min(V)), q(max(V))), 'average': (q(sum(U)/len(U)),)*2 + (q(sum(V)/len(V)),)*2}
        I = ['-f','rawvideo','-s',f'{w}x{h}','-pix_fmt',p,'-i','in.raw']
        for mode in ('minmax','average') + (() if BIG else ('median',)):
            outs = {}; er = []
            for t in (1, 2, 3, 8, 64):
                r = run(['-filter_threads',str(t)] + I + ['-vf',f'colorcorrect=analyze={mode}','-f','rawvideo','-'])
                outs[t] = r[1]; er += san(r[2]) + ([f'rc={r[0]}'] if r[0] else [])
            if mode == 'median': print(f'{n:12}{w}x{h} {p:12}{mode:8} same for all threads: {len(set(outs.values())) == 1}', er[:2] or ''); continue
            bl, bh, rl, rh = par[mode]
            o = run(I + ['-vf',f'colorcorrect=bl={bl}:bh={bh}:rl={rl}:rh={rh}','-f','rawvideo','-'])[1]; oU, oV = plane(o, 0), plane(o, 1)
            res = []
            for t, x in outs.items():
                if len(x) != len(o): res.append(f't{t}:SIZE{len(x)}'); continue
                if x == o: res.append(f't{t}:='); continue
                df = [abs(a - b) for A, B in ((plane(x, 0), oU), (plane(x, 1), oV)) for a, b in zip(A, B)]
                res.append(f't{t}:max{max(df)},mean{sum(df)/len(df):.2f}')
            print(f'{n:12}{w}x{h} {p:12}{mode:8} vs manual oracle: ' + ' '.join(res), 'ALLSAME' if len(set(outs.values())) == 1 else 'DIFFER', er[:2] or '', flush=True)
