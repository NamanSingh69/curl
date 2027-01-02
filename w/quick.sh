export REPO=https://github.com/NamanSingh69/rails REF=check-from-subquery3
source ./rails_env.sh
full_bundle
for a in sqlite3 postgresql trilogy; do for s in 1 2; do ADAPTER=$a SEED=$s timeout 400 bundle exec ruby fromfuzz.rb 2>&1 | cut -c1-900; done; done
cd rails; L=activerecord/lib/active_record/relation.rb; T="test/cases/relation/delete_all_test.rb test/cases/relation/update_all_test.rb"
N="/(in_from|index_hint|cte_in)/"
for a in sqlite3 postgresql trilogy; do echo "== new tests $a"; rails_test $a $T -n "$N" | grep -vE "^\s*$|Please|^    .*(gems|lib.active_record|activesupport)" | cut -c1-400 | head -60; done
for i in mysql:5.7 mariadb:10.6 mariadb:11.8; do
  docker rm -f my >/dev/null 2>&1; docker run -d -e MYSQL_ALLOW_EMPTY_PASSWORD=1 -p 3306:3306 --name my $i >/dev/null 2>&1
  for n in $(seq 90); do mysql -uroot -h127.0.0.1 -e "create database if not exists fuzz" >/dev/null 2>&1 && break; sleep 1; done; sleep 5
  echo "== $i"; mysql -uroot -h127.0.0.1 -e "select version(); create database if not exists fuzz" 2>&1
  (cd $W; ADAPTER=trilogy SEED=3 timeout 400 bundle exec ruby fromfuzz.rb 2>&1 | cut -c1-900)
  rails_test trilogy $T 2>&1 | grep -E "^[A-Za-z:]+Test#|^[0-9]+ runs|Expected|Actual|Error:" | cut -c1-300 | head -40
done
