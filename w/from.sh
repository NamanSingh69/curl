export REPO=https://github.com/NamanSingh69/rails REF=check-from-subquery1
source ./rails_env.sh
for a in sqlite3 postgresql trilogy; do ADAPTER=$a timeout 100 bundle exec ruby from.rb 2>&1 | cut -c1-260; done
