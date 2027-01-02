# delete_all / update_all on random relations with a subquery in `from`, against the loaded records.
require_relative "common"
srand((ENV["SEED"] || 1).to_i)
Author.insert_all!((1..4).map { |i| { id: i, name: "a#{i}", grade: i % 3 } })
Post.insert_all!((1..14).map { |i| { id: i, author_id: rand(1..5), score: rand(4), title: "t#{rand(3)}", spam: rand < 0.5 } })
Comment.insert_all!((1..20).map { |i| { id: i, post_id: rand(1..16), score: rand(4) } })
class Node < AR; self.table_name = "authors"; end

def sub
  r = Post.where(score: Array.new(rand(1..3)) { rand(4) })
  r = r.order(:score, :id).limit(rand(1..6)) if rand < 0.3
  r = r.order(id: :desc).limit(3).offset(rand(3)) if rand < 0.1
  r = r.joins(:author) if rand < 0.2
  r = r.select("posts.*, posts.score * 2 AS twice") if rand < 0.2
  r
end

def relation
  inner = sub
  r = case rand(5)
  when 0, 1 then Post.from(inner, :posts)
  when 2 then Post.from("(#{inner.to_sql}) posts")
  when 3 then Post.from("(SELECT * FROM (#{inner.to_sql}) a1 UNION SELECT * FROM (#{inner.to_sql}) a2) posts")
  else Post.from(inner.arel.as("posts"))
  end
  r = r.where(title: "t#{rand(3)}") if rand < 0.4
  r = r.where.not(id: [rand(1..14), rand(1..14)]) if rand < 0.3
  r = r.or(r.unscope(where: :title).where(id: rand(1..14))) if rand < 0.15
  if rand < 0.3
    r = r.joins(:author).where(authors: { grade: [0, 1] })
  elsif rand < 0.2
    r = r.where(id: Comment.where(score: [1, 2]).select(:post_id))
  elsif rand < 0.15
    r = r.joins(:comments).group("posts.id").having("COUNT(comments.id) > 1")
  end
  r = r.order("posts.title", "posts.id").limit(rand(1..4)) if rand < 0.3 && r.group_values.empty?
  r = r.offset(rand(0..2)) if r.limit_value && rand < 0.4
  r
end

bad = total = hit = errors = 0
all = Post.order(:id).pluck(:id)
(ENV["N"] || 1500).to_i.times do
  r = relation
  expected = r.pluck("posts.id").uniq.sort
  sql = nil
  [:delete, :update, :batches].each do |op|
    next if op == :batches && (r.limit_value || r.group_values.any? || !r.from_clause.value.is_a?(ActiveRecord::Relation) || r.from_clause.value.limit_value)
    got = nil
    Post.transaction do
      SQL.clear
      begin
        case op
        when :delete then r.spawn.delete_all; got = all - Post.ids
        when :update then r.spawn.update_all(hits: 7); got = Post.where(hits: 7).ids.sort
        else r.in_batches(of: 2, use_ranges: rand < 0.5).delete_all; got = all - Post.ids
        end
        sql = SQL.find { |s| s =~ /\A(DELETE|UPDATE)/ }
      rescue => e
        errors += 1; got = e.message[0, 200]; sql = SQL.last
      end
      raise ActiveRecord::Rollback
    end
    total += 1; hit += 1 if expected.any? && expected != all
    next if got == expected
    bad += 1
    puts "BAD #{op} expected #{expected} got #{got}\n    #{sql.to_s[0, 700]}" if bad <= 5
  end
end
puts "== #{A} #{Post.connection.select_value(A == "sqlite3" ? "select sqlite_version()" : "select version()")[0, 40]}: #{total} statements, #{hit} that hit some rows but not all, #{bad} wrong, #{errors} errors"
r = Post.from(Post.where(id: [1, 2]), :posts)
Post.transaction { SQL.clear; r.where(title: %w[t0 t1 t2]).delete_all; puts SQL.last; raise ActiveRecord::Rollback }
if A == "trilogy"
  key = "SELECT %s k.id FROM (SELECT * FROM (SELECT posts.* FROM posts WHERE id IN (1, 2)) posts) k"
  ["", "DISTINCT"].each do |d|
    Post.transaction do
      n = Post.connection.update("UPDATE posts SET hits = 1 WHERE (posts.id) IN (SELECT * FROM (#{key % d}) t)") rescue n = $!.message[0, 120]
      puts "  by hand, #{d.empty? ? "without DISTINCT" : d}: #{n}"
      raise ActiveRecord::Rollback
    end
  end
end
