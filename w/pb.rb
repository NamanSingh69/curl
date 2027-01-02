# frozen_string_literal: true
require "active_record"
A = ENV["ADAPTER"] || "sqlite3"
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:posts, force: true) { |t| t.string :title; t.integer :blog_id; t.integer :hits, default: 0; t.integer :comments_count, default: 0 }
  create_table(:blogs, force: true) { |t| t.string :name }
  create_table(:comments, force: true) { |t| t.integer :post_id }
end
W = []; ActiveRecord.deprecator.behavior = ->(m, *) { W << m }
class Post < ActiveRecord::Base; end
class Ranked < ActiveRecord::Base; self.table_name = "posts"; default_scope(all_queries: ENV["AQ"] == "1") { from(unscoped.select("posts.*, posts.id * 2 AS twice"), :posts) }; end
class Blog < ActiveRecord::Base; has_many :some, -> { from(Post.where(id: 1..3), :posts) }, class_name: "Post"; has_many :rankeds; end
class Comment < ActiveRecord::Base; belongs_to :post, class_name: "Ranked", counter_cache: :comments_count; end
Blog.create!(id: 1, name: "b"); Post.insert_all!((1..5).map { |i| { id: i, title: "p#{i}", blog_id: 1 } })
def t(l)
  W.clear; r = nil
  Post.transaction(requires_new: true) { r = begin; x = yield; x = x.class if x.is_a?(ActiveRecord::Base); x.inspect[0, 60]; rescue => e; "#{e.class} #{e.message[0, 100].tr("\n", " ")}"; end
    left = (Post.order(:id).ids rescue "?"); puts "R #{l}: #{r}, left #{left}, warnings #{W.size}"; raise ActiveRecord::Rollback }
end
q = Post.lease_connection; sub = Post.where(id: [1, 2]); P = q.quote_table_name("posts")
puts "R ---- #{A} AQ=#{ENV["AQ"]}"
puts "R -- advice under a default scope"
t("Ranked.where(id: rel.ids).delete_all") { Ranked.where(id: Ranked.where(id: 1).ids).delete_all }
t("Ranked.delete(1)") { Ranked.delete(1) }
t("blog.rankeds.delete_all") { Blog.find(1).rankeds.delete_all.size }
puts "R -- association with a from scope"
t("blog.some.delete(post 1)") { Blog.find(1).some.delete(Post.find(1)).size }
t("blog.some = []; save") { b = Blog.find(1); b.some = []; b.save! }
t("increment!") { Ranked.find(1).increment!(:hits) }
t("touchless update") { Ranked.find(1).update!(title: "z") }
t("create a comment with counter cache") { Comment.create!(post: Ranked.find(1)) }
puts "R -- batches"
t("in_batches.delete_all") { Post.from(sub, :posts).in_batches(of: 1).delete_all }
t("in_batches, block, unscope(:from)") { Post.from(sub, :posts).in_batches(of: 1) { |r| r.unscope(:from).delete_all } }
puts "R -- silent?"
{ "symbol other table" => :blogs, "arel table other" => Arel::Table.new(:blogs).alias("posts"), "comment first" => "/* x */ (#{sub.to_sql}) posts",
  "two items" => "blogs, (#{sub.to_sql}) posts", "join string" => "#{P} JOIN (SELECT 1 AS x) y ON #{P}.id = y.x",
  "LATERAL" => "LATERAL (#{sub.to_sql}) posts", "parens table" => "(#{P})", "table.as" => Post.arel_table.as(P), "identity" => Post.all }.each do |l, f|
  t(l + " read") { Post.from(f).pluck(Arel.sql("count(*)")) }
  t(l) { Post.from(f).delete_all }
end
puts "R -- a statement with an explicit outer alias"
{ "named" => "(#{sub.to_sql}) posts", "other name" => "(#{sub.to_sql}) subquery", "no key" => "(#{sub.select(:title).to_sql}) posts" }.each do |l, f|
  key = "posts.id IN (SELECT k.id FROM (SELECT * FROM #{f}) k)"
  t("delete #{l}") { q.delete("DELETE FROM #{P} WHERE #{key}") }
  t("update #{l}") { q.update("UPDATE #{P} SET hits = 9 WHERE #{key}"); q.select_values("SELECT id FROM posts WHERE hits = 9") }
end
