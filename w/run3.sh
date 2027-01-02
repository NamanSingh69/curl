source ./rails_env.sh
for a in $DBS; do ADAPTER=$a bundle exec ruby readd.rb > c.$a.log 2>&1; done
cat c.sqlite3.log; grep -h "WRONG\|ERROR\|ActiveRecord" c.postgresql.log c.trilogy.log
for v in 8.1.0 8.0.0 7.1.0 6.1.0; do mkdir -p r$v; ( cd r$v; unset BUNDLE_GEMFILE; RELEASE="~> $v" ruby ../readd.rb 2>&1 | grep "^ok\|WRONG\|ERROR\|ActiveRecord" ); done
