export REPO=https://github.com/NamanSingh69/rails REF=check-readd6
source ./rails_env.sh
full_bundle
cp readd.rb $W/; (cd $W; for a in sqlite3 postgresql trilogy; do ADAPTER=$a bundle exec ruby readd.rb | grep -E "^(ok|WRONG|ERROR|[a-z0-9]+ Active)" | cut -c1-150; done)
cd rails; L="activerecord/lib/active_record/transactions.rb activerecord/lib/active_record/persistence.rb activerecord/lib/active_record/associations/has_many_association.rb"; T=test/cases/associations/has_many_associations_test.rb
N="/again|unsaved_change_of_its|rolled_back|callbacks_see_the_foreign|scoped_association_keeps|rolling_back_keeps|unsaved_owner_of_the_same/"
echo "== new tests"; rails_test sqlite3 $T -n "$N" | grep -vE "^\s*$|Please" | head -40
git fetch -q --depth 1 https://github.com/rails/rails main; git checkout -q FETCH_HEAD -- $L
echo "== new tests, main"; rails_test sqlite3 $T -n "$N" | grep -E "^(HasMany|[0-9]+ runs)|Expected|Actual" | head -24
git checkout -q HEAD -- $L
( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails; bundle install --quiet; bundle exec rubocop $L activerecord/$T | tail -4 )
for a in sqlite3 trilogy postgresql; do echo "== suite $a"; rails_suite $a > $W/$a.txt 2>&1; grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test" -A3 $W/$a.txt | head -40; done
