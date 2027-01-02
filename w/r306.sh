export REPO=https://github.com/NamanSingh69/rails REF=check-ptps2
source ./rails_env.sh
full_bundle
F=activerecord/lib/active_record/associations/preloader/through_association.rb; cd rails
echo "== new tests, whole fix"; rails_test sqlite3 test/cases/associations/eager_test.rb -n "/through association/" | tail -4
echo "== new tests, fix before this commit"; git show HEAD~1:$F > $F; rails_test sqlite3 test/cases/associations/eager_test.rb -n "/through association/" | grep -E "^(EagerAssociationTest|bin/test|[0-9]+ runs|Expected|ActiveRecord)|Strict" | head -12
echo "== new tests, main"; git fetch -q --depth 1 https://github.com/rails/rails main; git show FETCH_HEAD:$F > $F; rails_test sqlite3 test/cases/associations/eager_test.rb -n "/through association/" | grep -E "^(EagerAssociationTest|bin/test|[0-9]+ runs|Expected)" | head -12
git checkout -q $F; git status --short
BUNDLE_GEMFILE=$W/rails/Gemfile bundle exec rubocop $F activerecord/test/cases/associations/eager_test.rb | tail -3
for a in sqlite3 trilogy postgresql; do echo "== suite $a"; rails_suite $a > $W/$a.txt 2>&1; grep -E "^[0-9]+ runs|^ +[0-9]+\) (Error|Failure)|Test#test_.*\[|^[A-Za-z:]+Test#test" $W/$a.txt | head -12; done
