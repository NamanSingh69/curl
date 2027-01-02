export REPO=https://github.com/NamanSingh69/rails REF=check-counter5 DBS=sqlite3
source ./rails_env.sh
git -C rails rev-parse HEAD
mkdir -p v/main/gem; git -C rails worktree add -q --detach $W/v/main/rails HEAD^; git -C v/main/rails log -1 --format='main is %h'
cp gem/Gemfile v/main/gem/; ( export BUNDLE_GEMFILE=$W/v/main/gem/Gemfile; bundle install --quiet )
p() { if [ $1 = main ]; then g=$W/v/main/gem/Gemfile; else g=$W/gem/Gemfile; fi; shift; BUNDLE_GEMFILE=$g bundle exec ruby probe5.rb "$@"; }
echo "## new"; p new named 2>&1
for v in main new; do for k in Post NPost; do p $v all $k 5 > all-$v-$k 2> e-$v-$k & p $v app $k > app-$v-$k 2> f-$v-$k & p $v rnd $k > rnd-$v-$k 2> g-$v-$k & done; p $v all LPost 4 > all-$v-LPost 2> e-$v-LPost & done; wait
cat e-* f-* g-* | head -5
ruby cmp5.rb | cut -c1-700
