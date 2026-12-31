set -e
[ -d src ] || git clone -q --depth 1 https://github.com/curl/curl src
[ -d .v ] || { uv venv -q .v; uv pip install -q --python .v impacket pyftpdlib; }
O="-DCURL_ENABLE_SSL=OFF -DCURL_USE_LIBPSL=OFF -DCURL_USE_LIBSSH2=OFF -DCURL_ZLIB=OFF -DCURL_BROTLI=OFF -DCURL_ZSTD=OFF -DUSE_NGHTTP2=OFF -DUSE_LIBIDN2=OFF -DCURL_DISABLE_LDAP=ON -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=OFF"
if [ ! -d b ]; then cmake -S src -B b $O -DCMAKE_C_FLAGS="-O1" >cm.log 2>&1 || { tail -20 cm.log; exit 1; }; make -C b -j6 >mk.log 2>&1 || { tail -20 mk.log; exit 1; }; fi
git -C src log -1 --format='%h %ad'; ls b/lib/*.so; b/src/curl -V | head -1
timeout 1500 .v/bin/python fz.py b/lib/libcurl-d.so 1
