export REPO=https://github.com/NamanSingh69/rails REF=check-nested-names5 DBS=sqlite3
source ./rails_env.sh
full_bundle
T=test/cases/relation/where_test.rb; N="/nested_joins|by_association_name/"
rails_test sqlite3 $T -n "$N" | cut -c1-250 | head -60
sed -i 's/klasses.first if klasses.one? .*/klasses.first/' rails/activerecord/lib/active_record/relation/query_methods.rb
echo "== without the two conditions"; rails_test sqlite3 $T -n "$N" | grep -E '^[A-Za-z:]+Test#|^[0-9]+ runs|Error|Expected' | cut -c1-250
