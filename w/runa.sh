sudo apt-get -qq update >/dev/null; sudo apt-get -qq install -y nasm ffmpeg >/dev/null
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cd ff; echo "MASTER $(git log -1 --format='%H %cd %s')"
git apply --check ../p1.patch && echo p1 applies; git apply --check ../p2.patch && echo p2 applies
./configure --enable-gpl --disable-doc --enable-memory-poisoning --assert-level=2 >/dev/null || exit 1
make -j4 >/dev/null 2>&1; cp ffmpeg ../ffold
echo "=== TESTS WITHOUT FIX"; git apply --include='tests/*' ../p1.patch ../p2.patch || { git apply --include='tests/*' ../p1.patch; git apply --include='tests/*' ../p2.patch; }
NEW="fate-filter-framepack-eof fate-filter-colorcorrect-minmax-threads"
for i in 1 2 3; do make -k $NEW 2>&1 | grep -E "failed|^[-+][0-9]"; done
git checkout -q -- libavfilter; echo "=== APPLY FIX"; git apply --include='libavfilter/*' ../p1.patch && git apply --include='libavfilter/*' ../p2.patch || exit 1
git status --short; make -j4 2>&1 | grep -A4 -E "vf_(framepack|colorcorrect).*(warning|error)"; cp ffmpeg ../ffnew
for t in 1 4; do for i in 1 2 3; do make -k $NEW THREADS=$t 2>&1 | grep -E "failed|Error" ; done; echo "new tests x3 THREADS=$t done"
make -k -j4 fate-filter THREADS=$t > f$t.log 2>&1; echo "fate-filter THREADS=$t exit $? tests $(grep -c ^TEST f$t.log)"; grep -E "failed|rror [0-9]" f$t.log | head; done
make fate-list | grep -E "colorcorrect|framepack"; grep -l -E "TESTSRC2|." tests/ref/fate/filter-framepack-columns-yuv420p16le | xargs cat
cd ..; mkdir t; cd t
echo "=== PACK distro"; ffmpeg -version | head -1; python3 -I ../probe.py /usr/bin/ffmpeg pack 4
echo "=== PACK old"; python3 -I ../probe.py ../ffold pack 10; echo "=== PACK new"; python3 -I ../probe.py ../ffnew pack 20
for v in old new; do echo "=== COLOR $v"; python3 -I ../probe.py ../ff$v color; echo "=== COLOR BIG $v"; python3 -I ../probe.py ../ff$v colorbig; done
echo "=== COLOR distro"; python3 -I ../probe.py /usr/bin/ffmpeg color | head -6
echo "=== default threads"; for v in old new; do for t in "" "-filter_threads 1"; do ../ff$v -v error $t -f lavfi -i smptebars=s=1280x720 -frames:v 1 -vf format=yuv420p,colorcorrect=analyze=minmax -f framemd5 - | tail -1; done; done
echo "=== patcheck"; cd ../ff; for p in 1 2; do tools/patcheck ../p$p.patch 2>&1 | tail -8; done
exit 0
