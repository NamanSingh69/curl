export REPO=https://github.com/NamanSingh69/rails REF=check-nested-names4
source ./rails_env.sh
full_bundle
cp alias.rb $W/ 2>/dev/null; (cd $W; bundle exec ruby alias.rb | cut -c1-600)
for a in sqlite3 postgresql trilogy; do ADAPTER=$a timeout 100 bundle exec ruby repro.rb > rep_$a.txt 2>&1; sed -n '/^== 3/,/^== 4/p' rep_$a.txt | cut -c1-260; done
cd rails; L="activerecord/lib/active_record/relation/query_methods.rb activerecord/lib/active_record/table_metadata.rb"; T="test/cases/relation/where_test.rb test/cases/associations/eager_test.rb test/cases/calculations_test.rb"
N="/nested_joins|nested_association_name|by_association_name/"
for a in sqlite3 postgresql trilogy; do echo "== new tests $a"; rails_test $a $T -n "$N" | grep -vE "^\s*$|Please" | head -40; done
git fetch -q --depth 1 https://github.com/rails/rails main; git checkout -q FETCH_HEAD -- $L
for a in sqlite3 postgresql trilogy; do echo "== new tests, code of main, $a"; rails_test $a $T -n "$N" | grep -E "^[A-Za-z:]+Test#|^[0-9]+ runs|Expected|Actual|Error:" | cut -c1-220 | head -30; done
git checkout -q HEAD -- $L
sed -i 's/klasses.first if klasses.one? .*/klasses.first/' activerecord/lib/active_record/relation/query_methods.rb; git diff | grep '^[+-]'
echo '== without the two conditions'; rails_test sqlite3 $T -n "$N" | grep -E '^[A-Za-z:]+Test#|^[0-9]+ runs' | cut -c1-220
git checkout -q HEAD -- $L
( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails; bundle install --quiet; bundle exec rubocop $L $(for t in $T; do echo activerecord/$t; done) | tail -4 )
for a in sqlite3 trilogy postgresql; do echo "== suite $a"; timeout 900 bash -c "$(declare -f rails_suite); rails_suite $a" > $W/$a.txt 2>&1; grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test" -A3 $W/$a.txt | head -40; done
