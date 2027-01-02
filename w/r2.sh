source ./rails_env.sh
for a in $DBS; do ADAPTER=$a timeout 100 bundle exec ruby repro.rb; done
for a in $DBS; do (ADAPTER=$a SECS=150 timeout 260 bundle exec ruby fuzz2.rb > f_$a.txt 2>&1) & done; wait
for a in $DBS; do echo "#### $a"; tail -n 400 f_$a.txt; done
