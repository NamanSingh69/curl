export DBS=sqlite3
source ./rails_env.sh
ADAPTER=sqlite3 bundle exec ruby ranges.rb 2>/dev/null
