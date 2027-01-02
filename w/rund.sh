sudo apt-get -qq update >/dev/null 2>&1; sudo apt-get -qq install -y nasm clang llvm >/dev/null 2>&1
T="fate-filter-framepack-eof-left fate-filter-framepack-eof-right"
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cp -r ff ffs; cd ff; echo "MASTER $(git log -1 --format='%H %cd')"
python3 ../addtest.py; C="--enable-gpl --disable-doc --disable-ffplay --assert-level=2"
./configure $C --enable-memory-poisoning >/dev/null; make -j4 >/dev/null 2>&1; cp ffmpeg ../ffold
git apply ../ours-fix.patch || exit 1
make -j4 2>&1 | grep -A4 -E "vf_framepack.*(warning|error)"; cp ffmpeg ../ffnew
make $T GEN=1 2>&1 | tail -3
loop() { for t in $T; do n=0; for i in $(seq $1); do make $t THREADS=$((i%4+1)) >/dev/null 2>&1 || n=$((n+1)); done; echo "$2 $t failed $n of $1"; done; }
loop 40 new
echo "=== content: framepack=sbs against hstack"
S="testsrc2=s=64x48:r=5:d=1,scale=flags=accurate_rnd+bitexact,format=yuv420p"
for g in "$S,split[l][b];[b]reverse[r];[l][r]" "$S,split[a][r];[a]reverse[l];[l][r]"; do for f in framepack=sbs hstack; do ../ffnew -v error -lavfi "${g}$f" -f framecrc - | grep -v '^#' | md5sum; done; done
echo "=== DIFF"; git add -A tests libavfilter; git diff --cached; echo "=== DIFFEND"
git diff --cached > ../full.patch; tools/patcheck ../full.patch 2>&1 | tail -4
fate() { make -k -j4 fate THREADS=$2 > $1.log 2>&1; echo "$1 exit $? tests $(grep -c ^TEST $1.log)"; grep -E "framepack" $1.log; grep -oE "^Test .* failed|fate-[a-z0-9_-]*\] Error.*" $1.log | head -20; }
fate plain1 1; fate plain4 4
for v in left-only right-only none; do git apply -R ../ours-fix.patch; [ $v = none ] || { git apply ../ours-fix.patch; sed -i "s/if (!s->input_views\[i\])\$/if (i == $([ $v = left-only ] && echo 1 || echo 0) || !s->input_views[i])/" libavfilter/vf_framepack.c; grep -n "if (i ==" libavfilter/vf_framepack.c; }
make -j4 ffmpeg 2>&1 | grep rror; loop 40 "fix=$v"
git show :libavfilter/vf_framepack.c > libavfilter/vf_framepack.c; done
echo "=== old code under load"; git apply -R ../ours-fix.patch; make -j4 ffmpeg 2>&1 | grep rror; for k in 1 2 3 4 5 6; do yes > /dev/null & done; loop 40 loaded-old; kill $(jobs -p); git show :libavfilter/vf_framepack.c > libavfilter/vf_framepack.c
cd ../ffs; git apply ../full.patch || exit 1; ./configure --toolchain=clang-asan-ubsan $C >/dev/null 2>&1; make -j4 >/dev/null 2>&1; cp ffmpeg ../ffsan
mkdir ../ub; export UBSAN_OPTIONS=log_path=$W/ub/u ASAN_OPTIONS=log_path=$W/ub/a
for t in $T; do make $t THREADS=1 >/dev/null 2>&1; echo "san THREADS=1 $t exit $?"; done; fate san4 4
echo "framepack reports: $(grep -rhE "vf_framepack" ../ub | wc -l)"; grep -rhE "ERROR: (Address|Leak)San" ../ub | sed 's/==[0-9]*==//; s/0x[0-9a-f]*//g' | sort | uniq -c | head -5
unset UBSAN_OPTIONS ASAN_OPTIONS; cd ..
mkdir t; cd t
for v in new san; do echo "=== PACK $v"; python3 -I ../probe3.py ../ff$v pack $([ $v = new ] && echo 10 || echo 2); done; cd ..
get() { mkdir src-$1; curl -sSfL https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/$2 | tar xz -C src-$1 --strip-components=1; cd src-$1
./configure --disable-x86asm --disable-inline-asm --disable-doc --disable-network --disable-autodetect --disable-ffprobe --disable-ffplay --enable-gpl --extra-cflags="-w -fpermissive" > c.log 2>&1 || tail -3 c.log
make -j4 ffmpeg > m.log 2>&1 || grep -m3 -E "rror" m.log; cp ffmpeg ../ff$1; cd ../t; echo "=== PACK $1"; python3 -I ../probe3.py ../ff$1 pack 10 | grep -E "two|same file|L=|GRAPH . reverse|shortest" ; cd ..; }
get prethread 9b8cc36ce0b2417469d78c68780c8796886c202e
get thread d119ae2fd82a494d9430ff4d4fc262961a68c598
get n71 refs/tags/n7.1
get n80 refs/tags/n8.0
get n91 refs/tags/n9.1
exit 0
