sudo apt-get -qq update >/dev/null; sudo apt-get -qq install -y nasm clang llvm >/dev/null
for c in 9db24ee26d 9db24ee26d^; do :; done
git init -q h; cd h; git remote add o https://github.com/FFmpeg/FFmpeg.git; git fetch -q --depth 2 o $(curl -s https://api.github.com/repos/FFmpeg/FFmpeg/commits/9db24ee26d | python3 -c 'import json,sys;print(json.load(sys.stdin)["sha"])')
git tag after FETCH_HEAD; git tag before FETCH_HEAD^
for c in before after; do git checkout -q $c; git log -1 --format="$c %h %cd %s"; ./configure --disable-everything --disable-x86asm --disable-inline-asm --disable-doc --disable-network --disable-autodetect --disable-ffprobe --disable-ffplay --enable-indev=lavfi --enable-filter=framepack,testsrc2,negate,split,scale,format,noise,null,hstack,vstack,crop,select,tpad,reverse,sine,aresample,movie --enable-decoder=rawvideo,wrapped_avframe,mpeg4,ffv1,pcm_s16le,mpeg2video --enable-encoder=rawvideo,wrapped_avframe,mpeg4,ffv1,pcm_s16le,mpeg2video --enable-demuxer=yuv4mpegpipe,matroska,mpegts --enable-muxer=yuv4mpegpipe,framemd5,matroska,mpegts --enable-protocol=file,pipe --enable-parser=mpeg4video,mpegvideo --extra-cflags=-w > c.log 2>&1 || tail -3 c.log
make -j4 ffmpeg > m.log 2>&1 || grep -m3 rror m.log; cp ffmpeg ../ff$c; done; cd ..
mkdir t; cd t; for c in before after; do echo "=== PACK $c"; python3 -I ../probe.py ../ff$c pack 3 | head -13; done; cd ..
git clone -q --depth 1 https://github.com/FFmpeg/FFmpeg.git ff; cd ff; git apply ../p1.patch && git apply ../p2.patch || exit 1
./configure --toolchain=clang-asan-ubsan --enable-gpl --disable-doc --disable-ffplay --assert-level=2 > c.log 2>&1 || { tail -5 c.log; exit 1; }
make -j4 > m.log 2>&1 || { grep -m5 -i error m.log; exit 1; }
export ASAN_OPTIONS=detect_leaks=1
for t in 1 4; do make -k -j4 fate-filter THREADS=$t > f$t.log 2>&1; echo "SAN fate-filter THREADS=$t exit $? tests $(grep -c ^TEST f$t.log)"; grep -E "failed" f$t.log | head; grep -rhoE "vf_(framepack|colorcorrect)\.c:[0-9:]+ runtime error.*|(ERROR|SUMMARY): [A-Za-z]*Sanitizer.*" tests/data/fate/*.err | sort | uniq -c | head; done
cd ../t; echo "=== SAN PACK new"; python3 -I ../probe.py ../ff/ffmpeg pack 2; echo "=== SAN COLOR new"; python3 -I ../probe.py ../ff/ffmpeg color; echo "=== SAN BIG new"; python3 -I ../probe.py ../ff/ffmpeg colorbig
cd ../ff; git apply -R ../p2.patch; make -j4 ffmpeg >/dev/null 2>&1; echo "=== SAN overflow, old code 8K"; for f in yuv444p yuv422p; do for t in 1 2 3 4; do echo "$f t$t"; ./ffmpeg -v error -filter_threads $t -f lavfi -i smptebars=s=7680x4320 -frames:v 1 -vf format=$f,colorcorrect=analyze=average -f null - 2>&1 | grep -m2 -E "vf_colorcorrect.*runtime"; done; done
exit 0
