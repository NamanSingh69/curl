sudo apt-get -qq update >/dev/null 2>&1; sudo apt-get -qq install -y nasm clang llvm ffmpeg >/dev/null 2>&1
get() { mkdir src-$1; curl -sSfL https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/$2 | tar xz -C src-$1 --strip-components=1; cd src-$1
./configure --disable-x86asm --disable-inline-asm --disable-doc --disable-network --disable-autodetect --disable-ffprobe --disable-ffplay --enable-gpl --extra-cflags="-w -fpermissive" > c.log 2>&1 || tail -3 c.log
make -j4 ffmpeg > m.log 2>&1 || grep -m3 -E "rror" m.log; cp ffmpeg ../ff$1; cd ..; }
get before c22665ae691ca313793330bfa7c9a2b70d53cbdf
get after 9db24ee26ded46d1712c6cd45b560c177c8fe521
get n70 refs/tags/n7.0
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cd ff; echo "MASTER $(git log -1 --format='%H %cd')"
git apply --include='tests/*' ../p1.patch; git apply --include='tests/*' ../p2.patch
C="--enable-gpl --disable-doc --disable-ffplay --assert-level=2"
./configure $C --enable-memory-poisoning >/dev/null; make -j4 >/dev/null 2>&1; cp ffmpeg ../ffold
fl() { make fate-list | grep -E "^fate-filter"; }
echo "tests without samples: $(fl | wc -l)"
echo "=== eof test, old code, 40 times each"
for t in 1 4; do n=0; for i in $(seq 40); do make fate-filter-framepack-eof THREADS=$t >/dev/null 2>&1 || n=$((n+1)); done; echo "THREADS=$t failed $n of 40"; done
fate() { make -k -j4 $(fl) THREADS=$2 > $1.log 2>&1; echo "$1 exit $? tests $(grep -c ^TEST $1.log)"; grep -oE "^Test .* failed|fate-[a-z0-9-]*. Error.*" $1.log | head -20; }
fate old4 4
git apply --include='libavfilter/*' ../p1.patch; git apply --include='libavfilter/*' ../p2.patch; git diff --stat -- libavfilter | cat
make -j4 >/dev/null 2>&1; cp ffmpeg ../ffnew
echo "=== eof test, new code"; n=0; for i in $(seq 40); do make fate-filter-framepack-eof THREADS=$((i%4+1)) >/dev/null 2>&1 || n=$((n+1)); done; echo "failed $n of 40"
fate new1 1; fate new4 4
mkdir ../ub ../san; cd ../san
../ff/configure --help >/dev/null; cp -r ../ff ../ffs; cd ../ffs; make distclean >/dev/null 2>&1
./configure --toolchain=clang-asan-ubsan $C >/dev/null 2>&1; make -j4 >/dev/null 2>&1; cp ffmpeg ../ffsan
export UBSAN_OPTIONS=log_path=$W/ub/u ASAN_OPTIONS=log_path=$W/ub/a
fate san1 1; fate san4 4
echo "reports from the two files:"; grep -rhE "vf_(framepack|colorcorrect)" ../ub | sort | uniq -c | head
echo "report files: $(ls ../ub | wc -l)"; grep -rhE "ERROR: (Address|Leak)San|runtime error" ../ub | sed 's/==[0-9]*==//; s/0x[0-9a-f]*//g' | sort | uniq -c | sort -rn | head -8
unset UBSAN_OPTIONS ASAN_OPTIONS
cd ..; mkdir t; cd t
for v in before after n70; do echo "=== PACK $v"; python3 -I ../probe2.py ../ff$v pack 5; done
echo "=== PACK 6.1.1"; python3 -I ../probe2.py /usr/bin/ffmpeg pack 5
echo "=== PACK old"; python3 -I ../probe2.py ../ffold pack 10
echo "=== PACK new"; python3 -I ../probe2.py ../ffnew pack 10
echo "=== PACK san"; python3 -I ../probe2.py ../ffsan pack 2
for v in old new san; do echo "=== COLOR $v"; python3 -I ../probe2.py ../ff$v color; done
exit 0
