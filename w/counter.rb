# frozen_string_literal: true
if ENV["RELEASE"]
  require "bundler/inline"
  gemfile(true, quiet: true) { source "https://rubygems.org"; gem "activerecord", ENV["RELEASE"]; gem "sqlite3" }
end
require "active_record"
A = ENV.fetch("ADAPTER", "sqlite3")
ActiveRecord::Base.establish_connection(case A
  when "sqlite3" then { adapter: "sqlite3", database: ":memory:" }
  when "postgresql" then { adapter: "postgresql", host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres" }
  else { adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz" } end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:posts, force: true) { |t| t.string :title; t.integer :comments_count, default: 0, null: false; t.datetime :updated_at }
  create_table(:comments, force: true) { |t| t.integer :post_id; t.string :body }
end
class Post < ActiveRecord::Base; has_many :comments; end
class Comment < ActiveRecord::Base; belongs_to :post, counter_cache: true; end
puts "#{A} ActiveRecord #{ActiveRecord.version}"
S = []; ActiveSupport::Notifications.subscribe("sql.active_record") { |*, p| S << [p[:sql], (p[:type_casted_binds].respond_to?(:call) ? p[:type_casted_binds].call : p[:type_casted_binds])] unless p[:name] == "SCHEMA" }
def check(name)
  Comment.delete_all; Post.delete_all; S.clear
  post = yield; s = S.dup; row = Post.find(post.id)
  n = Comment.where(post_id: post.id).count
  puts "#{row.comments_count == n ? "ok   " : "WRONG"} #{name}: comments_count #{row.comments_count}, comments #{n}, in memory #{post.comments_count}"
  s.each { |q, b| puts "        #{q[0, 170]} #{b.inspect}" } if row.comments_count != n
rescue StandardError => e
  puts "ERROR #{name}: #{e.class} #{e.message[0, 200]}"
end
def rolled(err = true, **o) = (begin; ActiveRecord::Base.transaction(**o) { yield; raise "connection lost" }; rescue RuntimeError; end)

check("1 new post with built comment, transaction rolled back, save! again") { p = Post.new(title: "a"); p.comments.build(body: "x"); rolled { p.save! }; p.save!; p }
check("2 same, two attempts fail") { p = Post.new(title: "a"); p.comments.build(body: "x"); 2.times { rolled { p.save! } }; p.save!; p }
check("3 post and comment created one after the other, both again") { p = Post.new(title: "a"); c = Comment.new(body: "x"); go = -> { p.save!; c.post = p; c.save! }; rolled { go.() }; go.(); p }
check("4 existing post, comments.create! rolled back, post.update!") { p = Post.create!(title: "a"); rolled { p.comments.create!(body: "x") }; p.comments.reset; p.update!(title: "b"); p }
check("5 existing post, update! and comments.create! rolled back, update! again") { p = Post.create!(title: "a"); rolled { p.update!(title: "b"); p.comments.create!(body: "x") }; p.comments.reset; p.update!(title: "b"); p }
check("6 the same with the comment kept in the association") { p = Post.create!(title: "a"); rolled { p.update!(title: "b"); p.comments.create!(body: "x") }; p.update!(title: "b"); p }
check("7 create! comment first, then update!, rolled back, both again") { p = Post.create!(title: "a"); go = -> { Comment.create!(post: p, body: "x"); p.update!(title: "b") }; rolled { go.() }; go.(); p }
check("8 destroy of a comment and update! rolled back, both again") { p = Post.create!(title: "a"); cs = [p.comments.create!(body: "x"), p.comments.create!(body: "y")]; go = -> { p.update!(title: p.title + "b"); p.comments.destroy(Comment.find(cs[0].id)) }; rolled { go.() }; p.comments.reset; go.(); p }
check("9 rollback inside an outer transaction (savepoint), save! again") { p = Post.new(title: "a"); p.comments.build(body: "x"); ActiveRecord::Base.transaction { rolled(requires_new: true) { p.save! }; p.save! }; p }
class Strict < ActiveRecord::Base; self.table_name = "posts"; has_many :comments, foreign_key: :post_id, class_name: "SComment"; after_create { raise "mail server down" if $down }; end
class SComment < ActiveRecord::Base; self.table_name = "comments"; belongs_to :post, class_name: "Strict", counter_cache: :comments_count; end
check("10 no transaction block: after_create callback raises once, save! again") { p = Strict.new(title: "a"); p.comments.build(body: "x"); $down = true; begin; p.save!; rescue RuntimeError; end; $down = false; p.save!; p }
class Strict2 < ActiveRecord::Base; self.table_name = "posts"; has_many :comments, foreign_key: :post_id, class_name: "VComment"; end
class VComment < ActiveRecord::Base; self.table_name = "comments"; belongs_to :post, class_name: "Strict2", counter_cache: :comments_count; before_create { throw :abort if body == "bad" }; end
check("11 second comment stops the save, is corrected, save! again") { p = Strict2.new(title: "a"); p.comments.build(body: "x"); b = p.comments.build(body: "bad"); puts "        first save: #{begin; p.save; rescue => e; e.class; end}"; b.body = "good"; p.save!; p }
check("12 create two comments in one rolled back transaction on existing post, then post saved") { p = Post.create!(title: "a"); rolled { p.touch; p.comments.create!(body: "x"); p.comments.create!(body: "y") }; p.comments.reset; p.title = "z"; p.save!; p }
