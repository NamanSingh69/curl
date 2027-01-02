source ./rails_env.sh
for a in $DBS; do ADAPTER=$a bundle exec ruby counter.rb > c.$a.log 2>&1; done
cat c.sqlite3.log; grep -h "WRONG\|ERROR\|ActiveRecord" c.postgresql.log c.trilogy.log
for v in 8.1.0 8.0.0 7.1.0; do mkdir -p r$v; ( cd r$v; unset BUNDLE_GEMFILE; RELEASE="~> $v" ruby ../counter.rb 2>&1 | grep "^ok\|WRONG\|ERROR\|ActiveRecord" ); done
for s in 1 2; do for f in tx graph; do SEED=$s SECS=100 bundle exec ruby $f.rb > $f.$s.log 2>&1 & done; done; wait
for f in tx graph; do echo "=== $f"; grep -h RESULT $f.*.log; head -c 24000 $f.1.log; done
