export REPO=https://github.com/NamanSingh69/rails REF=check-counter4 DBS=sqlite3
source ./rails_env.sh
mkdir -p v/main/gem; git -C rails worktree add -q --detach $W/v/main/rails HEAD^; git -C v/main/rails log -1 --format='main is %h'
cp gem/Gemfile v/main/gem/; ( export BUNDLE_GEMFILE=$W/v/main/gem/Gemfile; bundle install --quiet )
p() { if [ $1 = main ]; then g=$W/v/main/gem/Gemfile; else g=$W/gem/Gemfile; fi; shift; BUNDLE_GEMFILE=$g bundle exec ruby probe4.rb "$@"; }
for i in 1 2 3; do for v in main new; do echo "$v $(p $v time)"; done; done
for v in main new; do echo "## $v"; p $v named 2>&1; done
for k in Post NPost; do for v in main new; do p $v all $k 5 > all-$v-$k 2> e-$v-$k & done; done; wait
for v in main new; do p $v all LPost 4 > all-$v-LPost 2> e-$v-LPost & for k in Post NPost; do p $v app $k > app-$v-$k 2> f-$v-$k & done; done; wait
cat e-* f-* | head -5
ruby cmp4.rb | cut -c1-900
full_bundle
T="test/cases/transactions_test.rb test/cases/associations/has_many_associations_test.rb test/cases/counter_cache_test.rb test/cases/associations/belongs_to_associations_test.rb test/cases/transaction_callbacks_test.rb"
echo "== tests"; rails_test sqlite3 $T 2>&1 | grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test|Failure|Error" | head -20
