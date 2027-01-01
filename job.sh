sudo apt-get -qq update >/dev/null; sudo apt-get -qq install -y nasm valgrind >/dev/null
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cd ff; git log -1 --format='%H %s'
git apply ../tests.patch || exit 1
./configure --enable-memory-poisoning --assert-level=2 --disable-doc >/dev/null || exit 1
make -j4 ffmpeg >/dev/null 2>&1; echo "=== WITHOUT FIX"
./ffmpeg -v error -f lavfi -i "color=orange:s=720x486,format=yuv420p" -vf il -frames:v 1 -f rawvideo out.raw
python3 -c "
d=open('out.raw','rb').read(); Y=720*486; C=360*243
for n,o in (('U',Y),('V',Y+C)): print(n,[set(d[o+360*i:o+360*i+360]) for i in (241,242)])"
python3 -I ../il.py ./ffmpeg
git apply ../fix.patch || exit 1
make -j4 ffmpeg 2>&1 | grep -A5 -E "vf_il.*(warning|error)"; echo "=== WITH FIX"
python3 -I ../il.py ./ffmpeg
T=$(echo fate-filter-il-{none,deinterleave,deinterleave-swap,roundtrip,roundtrip-swap})
make $T GEN=1 2>&1 | tail -5
for f in tests/ref/fate/filter-il-*; do echo "REF $f"; cat $f; done
echo "SOURCE"; ./ffmpeg -v error -f lavfi -i testsrc2=s=38x25:r=1:d=1 -pix_fmt yuv420p -f framecrc - | tail -1
valgrind -q --error-exitcode=9 ./ffmpeg -cpuflags 0 -v error -f lavfi -i testsrc2=s=38x25:r=1:d=1 -vf il=l=d:c=d:ls=1,il=l=i:c=i:ls=1 -pix_fmt yuv420p -f framecrc - | tail -1; echo "valgrind ${PIPESTATUS[0]}"
git apply -R ../fix.patch; make -j4 ffmpeg >/dev/null 2>&1; echo "=== TESTS ON OLD CODE"
make -k $T 2>&1 | grep -E "^TEST|failed|Error"
exit 0
