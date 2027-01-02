export REPO=https://github.com/NamanSingh69/rails REF=check-counter-rollback DBS=sqlite3
source ./rails_env.sh
git -C rails fetch -q --depth 50 origin has-many-add-removed-again; O=$(git -C rails rev-parse --verify FETCH_HEAD)
mkdir -p v/main v/merged
git -C rails worktree add -q --detach $W/v/main/rails HEAD^; git -C rails worktree add -q --detach $W/v/merged/rails HEAD
F=activerecord/lib/active_record/transactions.rb
( cd v/merged/rails; git -c user.name=x -c user.email=x@example.com merge --no-commit $O 2>&1 | tail -1; cp $W/merged.rb $F; ruby -c $F; git diff --stat HEAD -- activerecord/lib )
for v in main merged; do mkdir -p v/$v/gem; cp gem/Gemfile v/$v/gem/; cp probe.rb v/$v/; ( export BUNDLE_GEMFILE=$W/v/$v/gem/Gemfile; bundle install --quiet ); done
( cd v/main; export BUNDLE_GEMFILE=$W/v/main/gem/Gemfile; L=main bundle exec ruby probe.rb >/dev/null 2>&1 )
L=patch bundle exec ruby probe.rb > p.txt 2>&1
echo "##### merged"; ( cd v/merged; export BUNDLE_GEMFILE=$W/v/merged/gem/Gemfile; L=merged bundle exec ruby probe.rb 2>&1 | grep -E "^ALL|nullify|comment.post_id|WRONG|ERROR|\[" | cut -c1-200 )
for k in Post-new Post-saved NPost-new NPost-saved LPost-new LPost-saved; do
  cut -d: -f1 v/main/bad-main-$k | sort > a; cut -d: -f1 bad-patch-$k | sort > b; cut -d: -f1 v/merged/bad-merged-$k | sort > c
  echo "$k: right on main, wrong with patch $(comm -13 a b | wc -l) [$(comm -13 a b | head -8 | tr '\n' ' ')]; right with patch, wrong merged $(comm -13 b c | wc -l) [$(comm -13 b c | head -5 | tr '\n' ' ')]"
  for s in $(comm -13 a b | head -3); do grep -F "$s:" bad-patch-$k | head -1; done
done
echo "without reload and create by id, wrong with patch:"; for k in Post-new Post-saved NPost-new NPost-saved LPost-new LPost-saved; do echo "$k $(cut -d: -f1 bad-patch-$k | grep -vc '[ir]')"; done
export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"
T="test/cases/transactions_test.rb test/cases/associations/has_many_associations_test.rb test/cases/counter_cache_test.rb test/cases/associations/belongs_to_associations_test.rb test/cases/transaction_callbacks_test.rb"
echo "== tests merged"; ( unset BUNDLE_GEMFILE; cd v/merged/rails; bundle install --quiet; cd activerecord; ARCONN=sqlite3 bin/test $T 2>&1 | grep -E "^[0-9]+ runs|^[A-Za-z:]+Test#test|Failure|Error" | head -20 )
