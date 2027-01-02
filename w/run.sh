export REPO=https://github.com/NamanSingh69/rails REF=check-nested-names2
source ./rails_env.sh
L=activerecord/lib/active_record/relation/query_methods.rb
echo "#### A patch"; for a in sqlite3 postgresql trilogy; do ADAPTER=$a bundle exec ruby pa.rb 2>&1 | grep -E "^R|Error|error" | cut -c1-260; done; bundle exec ruby fz.rb 2>&1 | tail -8 | cut -c1-300
git -C rails fetch -q --depth 1 https://github.com/rails/rails 5c688a301d 2>/dev/null || git -C rails fetch -q --depth 1 https://github.com/rails/rails main
git -C rails show HEAD~1:$L > rails/$L
echo "#### A main"; for a in sqlite3 postgresql trilogy; do ADAPTER=$a bundle exec ruby pa.rb 2>&1 | grep -E "^R|Error|error" | cut -c1-260; done; bundle exec ruby fz.rb 2>&1 | tail -8 | cut -c1-300
git -C rails checkout -q -- $L
git -C rails fetch -q --depth 5 https://github.com/NamanSingh69/rails check-from-subquery1; git -C rails checkout -q FETCH_HEAD; git -C rails log -1 --format=%h
echo "#### B"; for a in sqlite3 postgresql trilogy; do ADAPTER=$a bundle exec ruby pb.rb 2>&1 | grep -E "^R|rror" | cut -c1-240; done
AQ=1 bundle exec ruby pb.rb 2>&1 | grep -E "^R (--|inc|touchl|create)|rror" | cut -c1-240
