export REPO=https://github.com/NamanSingh69/rails REF=check-counter-rollback
source ./rails_env.sh
full_bundle
for f in counter existing; do bundle exec ruby $f.rb 2>&1 | grep -E "^(ok|WRONG|ERROR)" | cut -c1-170; done
cd rails; L="activerecord/lib/active_record/transactions.rb activerecord/lib/active_record/associations/belongs_to_association.rb activerecord/lib/active_record/associations/has_many_association.rb"; T=test/cases/transactions_test.rb
echo "== new tests"; rails_test sqlite3 $T -n "/counter_cache/" | grep -vE "^\s*$|Please" | head -60
git fetch -q --depth 1 https://github.com/rails/rails main; git checkout -q FETCH_HEAD -- $L
echo "== new tests, main"; rails_test sqlite3 $T -n "/counter_cache/" | grep -E "Test#test|^[0-9]+ runs|Expected|Actual" | head -40
git checkout -q HEAD -- $L; git status --short | head
( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails; bundle install --quiet; bundle exec rubocop $L activerecord/$T | tail -12 )
for a in sqlite3 trilogy postgresql; do echo "== suite $a"; rails_suite $a > $W/$a.txt 2>&1; grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test.*:$|^ *[0-9]+\) |Error:|Failure:" -A4 $W/$a.txt | head -50; done
