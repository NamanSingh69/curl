export REPO=https://github.com/NamanSingh69/rails REF=check-from-subquery4 DBS=trilogy
source ./rails_env.sh
full_bundle
F=rails/activerecord/lib/active_record/relation.rb; cp $F $W/rel.rb
echo "== flaky test, trilogy"
for c in branch main; do
  [ $c = main ] && (cd rails; git fetch -q --depth 1 https://github.com/rails/rails main; git checkout -q FETCH_HEAD -- activerecord/lib)
  for s in $(seq 12); do rails_test trilogy test/cases/associations/association_scope_limit_test.rb --seed $s | grep -E "^[0-9]+ runs|^[A-Za-z]+Test#" | cut -c1-200 | sed "s/^/$c $s: /"; done
done
(cd rails; git checkout -q HEAD -- activerecord/lib)
cat > forms.rb <<'R'
require_relative "common"
Post.insert_all!((1..6).map { |i| { id: i, title: "t#{i}", score: i } })
inner = { "where" => "(SELECT posts.* FROM posts WHERE score < 3) posts", "plain" => "(SELECT posts.* FROM posts) posts", "limit" => "(SELECT posts.* FROM posts ORDER BY id LIMIT 2) posts", "table" => "posts" }
inner.each do |n, f|
  { "k only" => "SELECT k.id FROM (SELECT * FROM #{f}) k", "k and t" => "SELECT * FROM (SELECT k.id FROM (SELECT * FROM #{f}) k) t", "k and t distinct" => "SELECT * FROM (SELECT DISTINCT k.id FROM (SELECT * FROM #{f}) k) t" }.each do |m, q|
    r = ["UPDATE posts SET hits = 1 WHERE (posts.id) IN (#{q})", "DELETE FROM posts WHERE (posts.id) IN (#{q})", "DELETE FROM posts WHERE posts.title = 't1' AND (posts.id) IN (#{q})", "UPDATE posts INNER JOIN comments ON comments.post_id = posts.id SET posts.hits = 1 WHERE (posts.id) IN (#{q})", "DELETE posts FROM posts INNER JOIN comments ON comments.post_id = posts.id WHERE (posts.id) IN (#{q})"].map do |sql|
      v = nil
      Post.transaction { v = (Post.connection.update(sql) rescue $!.message[/\d{4}/]); raise ActiveRecord::Rollback }
      v
    end
    puts "  #{n}, #{m}: #{r.inspect}"
  end
end
R
for i in mysql:8.4 mysql:5.7 mariadb:10.6 mariadb:11.8; do
  docker rm -f my >/dev/null 2>&1; docker run -d -e MYSQL_ALLOW_EMPTY_PASSWORD=1 -p 3306:3306 --name my $i >/dev/null 2>&1
  for n in $(seq 90); do mysql -uroot -h127.0.0.1 -e "create database if not exists fuzz" >/dev/null 2>&1 && break; sleep 1; done; sleep 6
  echo "== $i"; mysql -uroot -h127.0.0.1 -e "create database if not exists fuzz" 2>&1
  ADAPTER=trilogy bundle exec ruby forms.rb 2>&1 | cut -c1-200
  cp $W/rel.rb $F; echo "-- as it is"; ADAPTER=trilogy N=400 SEED=7 bundle exec ruby fromfuzz.rb 2>&1 | grep -v "^DELETE" | cut -c1-500
  sed -i 's/keys = keys.distinct.as/keys = keys.as/' $F; echo "-- without DISTINCT"; ADAPTER=trilogy N=400 SEED=7 bundle exec ruby fromfuzz.rb 2>&1 | grep -v "^DELETE" | cut -c1-500 | head -12
  cp $W/rel.rb $F
done
