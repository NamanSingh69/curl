source ./rails_env.sh
all() { for f in counter readd existing; do bundle exec ruby $f.rb 2>&1 | grep "^ok\|WRONG\|ERROR\|first"; done; }
echo "== before"; bundle exec ruby existing.rb
for v in 8.1.0; do mkdir -p r$v; cp counter.rb existing.rb r$v; ( cd r$v; unset BUNDLE_GEMFILE; RELEASE="~> $v" ruby existing.rb 2>&1 | grep "^ok\|WRONG\|ERROR" ); done
python3 fix.py; git -C rails diff --stat; echo "== after"; all
full_bundle; rails_suite sqlite3 2>&1 | tail -150
