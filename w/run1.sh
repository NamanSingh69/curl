export DBS=sqlite3
source ./rails_env.sh
for s in 1 2; do for f in tx graph; do SEED=$s SECS=${SECS:-100} bundle exec ruby $f.rb > $f.$s.log 2>&1 & done; done; wait
for f in tx graph; do echo "=== $f"; grep -h RESULT $f.*.log; head -c 24000 $f.1.log; tail -5 $f.2.log | cut -c1-300; done
