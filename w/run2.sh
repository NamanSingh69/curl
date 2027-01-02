export REPO=https://github.com/NamanSingh69/rails REF=check-nested-names2 DBS=sqlite3
source ./rails_env.sh
bundle exec ruby fz2.rb 2>&1 | tail -12 | cut -c1-320
