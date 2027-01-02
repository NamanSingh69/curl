export REPO=https://github.com/NamanSingh69/rails REF=check-counter2
source ./rails_env.sh
full_bundle
cp counter.rb existing.rb $W/; (cd $W; bundle exec ruby counter.rb | tail -25; bundle exec ruby existing.rb | tail -25)
cd rails; L="activerecord/lib/active_record/transactions.rb activerecord/lib/active_record/associations/has_many_association.rb activerecord/lib/active_record/associations/belongs_to_association.rb"; T=test/cases/transactions_test.rb
N="/counter_cache/"
echo "== new tests"; rails_test sqlite3 $T -n "$N" | grep -vE "^\s*$|Please" | head -40
git fetch -q --depth 1 https://github.com/rails/rails main; git checkout -q FETCH_HEAD -- $L
echo "== new tests, main"; rails_test sqlite3 $T -n "$N" | grep -E "^(HasMany|[0-9]+ runs)|Expected|Actual" | head -24
git checkout -q HEAD -- $L
( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails; bundle install --quiet; bundle exec rubocop $L activerecord/$T | tail -4 )
for a in sqlite3 trilogy postgresql; do echo "== suite $a"; rails_suite $a > $W/$a.txt 2>&1; grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test" -A3 $W/$a.txt | head -40; done
