export REPO=https://github.com/NamanSingh69/rails REF=check-counter-rollback DBS=sqlite3
source ./rails_env.sh
# three separate trees: rails (patch), v/main/rails, v/merged/rails
git -C rails fetch -q --depth 50 origin has-many-add-removed-again
mkdir -p v/main v/merged
git -C rails worktree add -q --detach $W/v/main/rails HEAD^; git -C rails worktree add -q --detach $W/v/merged/rails HEAD
F=activerecord/lib/active_record/transactions.rb
( cd v/merged/rails; O=$(git -C $W/rails rev-parse --verify FETCH_HEAD)
  B=$(git merge-base HEAD $O); echo "base $B other $O"
  for r in HEAD $B $O; do git show $r:$F > $W/t-$r; done
  git -c user.name=x -c user.email=x@example.com merge --no-commit $O 2>&1 | tail -3
  git merge-file --union $W/t-HEAD $W/t-$B $W/t-$O; cp $W/t-HEAD $F; ruby -c $F; git diff HEAD -- $F | grep "^[+-]" )
for v in main merged; do mkdir -p v/$v/gem; cp gem/Gemfile v/$v/gem/; cp probe.rb v/$v/; ( export BUNDLE_GEMFILE=$W/v/$v/gem/Gemfile; bundle install --quiet ); done
echo "##### main"; ( cd v/main; export BUNDLE_GEMFILE=$W/v/main/gem/Gemfile; L=main bundle exec ruby probe.rb 2>&1 | cut -c1-330 )
echo "##### patch"; L=patch bundle exec ruby probe.rb 2>&1 | cut -c1-330
echo "##### wrong with the patch and not on main"
for k in Post-new Post-saved NPost-new NPost-saved LPost-new LPost-saved; do sort v/main/bad-main-$k > a; sort bad-patch-$k > b; echo "$k $(comm -13 a b | wc -l) $(comm -13 a b | head -8 | tr '\n' ' ')"; done
echo "##### merged"; ( cd v/merged; export BUNDLE_GEMFILE=$W/v/merged/gem/Gemfile; L=merged bundle exec ruby probe.rb 2>&1 | grep -E "^ALL|nullify|comment.post_id|WRONG|ERROR" | cut -c1-200 )
full_bundle
T="test/cases/transactions_test.rb test/cases/associations/has_many_associations_test.rb test/cases/counter_cache_test.rb test/cases/associations/belongs_to_associations_test.rb test/cases/transaction_callbacks_test.rb"
echo "== tests patch"; rails_test sqlite3 $T 2>&1 | grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test|Failure|Error" | head -20
echo "== tests merged"; ( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd v/merged/rails; bundle install --quiet; cd activerecord; ARCONN=sqlite3 bin/test $T 2>&1 | grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test|Failure|Error" | head -20 )
