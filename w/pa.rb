# frozen_string_literal: true
require "active_record"; require "benchmark"
A = ENV["ADAPTER"] || "sqlite3"
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:authors, force: true) { |t| t.string :name; t.integer :status; t.datetime :joined_at }
  create_table(:firms, force: true) { |t| t.string :name; t.string :status }
  create_table(:posts, force: true) { |t| t.integer :author_id; t.integer :firm_id; t.string :title }
  create_table(:comments, force: true) { |t| t.integer :post_id; t.integer :author_id; t.string :body }
end
class Author < ActiveRecord::Base; enum :status, { active: 0, retired: 1 }; end
class Firm < ActiveRecord::Base; end
class Post < ActiveRecord::Base; belongs_to :author; belongs_to :firm; end
class Comment < ActiveRecord::Base; belongs_to :post; end
class Comment2 < ActiveRecord::Base; self.table_name = "comments"; belongs_to :post; belongs_to :author, class_name: "Firm"; end
Time.zone = "Asia/Kolkata"; ActiveRecord::Base.time_zone_aware_attributes = true
Author.create!(id: 1, name: "a", status: 0, joined_at: Time.utc(2026, 1, 1, 12)); Author.create!(id: 2, name: "b", status: 1, joined_at: Time.utc(2026, 1, 2, 12))
Firm.create!(id: 1, name: "f", status: "open"); Firm.create!(id: 2, name: "g", status: "shut")
Post.create!(id: 1, author_id: 1, firm_id: 1, title: "p1"); Post.create!(id: 2, author_id: 2, firm_id: 2, title: "p2")
Comment.insert_all!([{ id: 1, post_id: 1, author_id: 1, body: "x" }, { id: 2, post_id: 2, author_id: 2, body: "y" }])
def t(l)
  r = begin; x = yield; x.is_a?(ActiveRecord::Relation) ? "#{x.order("comments.id").map(&:id)}   #{x.to_sql[/WHERE.*/m]}" : x.inspect; rescue => e; "#{e.class} #{e.message[0, 120].tr("\n", " ")}"; end
  puts "R #{l}: #{r}"
end
j = Comment.joins(post: :author)
puts "R ---- #{A}"
t("unscope string, expect [1,2]") { j.where(author: { name: "a" }).unscope(where: "author.name") }
t("unscope hash, expect [1,2]") { j.where(author: { name: "a" }).unscope(where: { author: :name }) }
t("unscope table name, expect [1,2]") { j.where(authors: { name: "a" }).unscope(where: "authors.name") }
t("where, joins, rewhere, expect [2]") { Comment.where(author: { name: "a" }).joins(post: :author).rewhere(author: { name: "b" }) }
t("same with table name, expect [2]") { Comment.where(authors: { name: "a" }).joins(post: :author).rewhere(authors: { name: "b" }) }
t("merge where without joins, expect [2]") { j.where(author: { name: "a" }).merge(Comment.where(author: { name: "b" })) }
t("merge joins after where, expect [2]") { Comment.where(author: { name: "a" }).merge(j.where(author: { name: "b" })) }
t("joins, where, rewhere, expect [2]") { j.where(author: { name: "a" }).rewhere(author: { name: "b" }) }
t("string join with the alias, firm status shut, expect [2]") { Comment.joins(post: :author).joins("INNER JOIN firms author ON author.id = posts.firm_id").where(author: { status: "shut" }) }
t("time string") { j.where(author: { joined_at: "2026-01-01 12:00:00" }) }
t("time pluck") { j.where(author: { name: "a" }).pluck("author.joined_at") }
t("enum integer, string integer, unknown") { [1, "1", [0, 1], nil, 0..1, "bogus"].map { |v| j.where(author: { status: v }).ids rescue $!.class } }
t("own association of that name not joined (Firm), enum retired, expect [2]") { Comment2.joins(post: :author).where(author: { status: "retired" }).map(&:id) }
t("or, expect [1,2]") { j.where(author: { status: "retired" }).or(j.where(author: { status: "active" })) }
t("where before joins, expect [2]") { Comment.where(author: { status: "retired" }).joins(post: :author) }
t("having/group") { j.group("author.status").having(author: { status: "retired" }).references(:author).count }
t("sum/min") { [j.where(author: { name: "b" }).minimum("author.status"), j.where(author: { name: "b" }).pluck(author: :status)] }
if A == "sqlite3"
  a = 3.times.map { Benchmark.realtime { 5000.times { j.where(author: { name: "a" }) } } }.min; b = 3.times.map { Benchmark.realtime { 5000.times { j.where(authors: { name: "a" }) } } }.min
  puts "R cost us per where: association name #{(a * 200).round(1)}, table name #{(b * 200).round(1)}"
end
