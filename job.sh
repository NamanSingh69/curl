sudo apt-get -qq update >/dev/null; sudo apt-get -qq install -y nasm >/dev/null
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cd ff; echo "MARK $(git log -1 --format='%H %s')"
git apply ../tests.patch ../fix.patch || exit 1
T=$(echo fate-filter-il-{none,deinterleave,deinterleave-swap,roundtrip,roundtrip-swap})
./configure --enable-gpl --enable-nonfree --enable-memory-poisoning --assert-level=2 >/dev/null || exit 1
make -j4 >/dev/null 2>&1; make $T GEN=1 >/dev/null 2>&1
for f in tests/ref/fate/filter-il-*; do echo "REF $f"; cat $f; done
echo "SOURCE"; ./ffmpeg -v error -f lavfi -i testsrc2=s=38x26:r=1:d=1 -pix_fmt yuv420p -f framecrc - | tail -1
make fate-rsync SAMPLES=$PWD/fate-suite >/dev/null 2>&1; du -sh fate-suite
make -k fate fate-build SAMPLES=$PWD/fate-suite -j4 > fate.log 2>&1; echo "FATE EXIT $?"; grep -c "^TEST" fate.log; grep -E "failed|Error [0-9]" fate.log | head -20; grep "filter-il" fate.log
git add -A tests libavfilter; git diff --cached > my.patch; tools/patcheck my.patch | tail -20
git apply -R ../fix.patch; make -j4 ffmpeg >/dev/null 2>&1; echo "=== TESTS ON OLD CODE"
make -k $T 2>&1 | grep -E "^TEST|failed|Error"
exit 0
