git clone -q --depth 1 -b check-cookie62 https://github.com/NamanSingh69/curl c; cd c
sudo apt-get -qq update >/dev/null; sudo apt-get install -y -qq libssl-dev libpsl-dev >/dev/null 2>&1
autoreconf -fi >/dev/null 2>&1; ./configure --with-openssl --enable-debug --enable-warnings --enable-werror >/dev/null 2>&1; make -j4 2>&1 | tail -2; make -j4 -C tests >/dev/null 2>&1
T=$(grep -lE "^cookies$" tests/data/test* | sed 's/.*test//' | tr '\n' ' ')
echo "== cookie tests: $T"
(cd tests; perl runtests.pl -a 62 $T 2>&1 | grep -E "^TESTDONE|^TESTFAIL|FAIL|^test 0062" | tail -8)
perl scripts/checksrc.pl -v lib/cookie.c | tail -2
git fetch -q --depth 1 https://github.com/curl/curl master; git checkout -q FETCH_HEAD -- lib/cookie.c; make -j4 >/dev/null 2>&1
echo "== test 62 with main's cookie.c"; (cd tests; perl runtests.pl -a 62 2>&1 | grep -E "^TESTDONE|^TESTFAIL" )
