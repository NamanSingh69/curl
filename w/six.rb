# frozen_string_literal: true
# One short program per find; prints expected and actual.
require "logger"
if ENV["AR"]
  require "bundler/inline"
  gemfile(true, quiet: true) { source "https://rubygems.org"; gem "activerecord", ENV["AR"]; gem "sqlite3", ENV["SQ"] }
end
require "active_record"
A = ENV["ADAPTER"] || "sqlite3"
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:authors, force: true) { |t| t.string :name; t.integer :status }
  create_table(:posts, force: true) { |t| t.integer :author_id; t.string :title; t.integer :score; t.string :state; t.boolean :spam }
  create_table(:comments, force: true) { |t| t.integer :post_id; t.string :state }
  create_table(:seats, primary_key: [:shop, :num], force: true) { |t| t.integer :shop; t.integer :num }
  create_table(:taggings, force: true) { |t| t.string :taggable_type; t.bigint :taggable_id }
end
class Author < ActiveRecord::Base; has_many :posts; ActiveRecord::VERSION::MAJOR >= 7 ? enum(:status, {active: 0, retired: 1}) : enum(status: {active: 0, retired: 1}); end
class Post < ActiveRecord::Base; belongs_to :author; has_many :comments; end
class Comment < ActiveRecord::Base; belongs_to :post; end
class Seat < ActiveRecord::Base; self.primary_key = [:shop, :num] if ActiveRecord::VERSION::STRING >= "7.1"; end
class Tagging < ActiveRecord::Base; belongs_to :taggable, polymorphic: true; end
Author.create!([{id: 1, name: "ann", status: 0}, {id: 2, name: "bob", status: 1}])
Post.create!([{id: 1, author_id: 1, title: "a", score: 5, state: "new", spam: true}, {id: 2, author_id: 2, title: "b", score: nil, state: "old", spam: false}, {id: 3, author_id: 2, title: "c", score: nil, state: "old", spam: false}])
Comment.create!([{id: 1, post_id: 1, state: "x"}, {id: 2, post_id: 1, state: "x"}, {id: 3, post_id: 2, state: "x"}])
ActiveRecord::Base.connection.execute("INSERT INTO seats (shop, num) VALUES (1, 1), (1, 2), (2, 1)")
Tagging.insert_all([{id: 1, taggable_type: "Post", taggable_id: 1}, {id: 2, taggable_type: "Author", taggable_id: 1}, {id: 3, taggable_type: "Author", taggable_id: 2}])
def t(name, want)
  got = nil
  ActiveRecord::Base.transaction(requires_new: true) { got = begin; yield; rescue StandardError, NotImplementedError => e; "#{e.class}: #{e.message.lines.first.strip[0, 90]}"; end; raise ActiveRecord::Rollback }
  puts "#{ActiveRecord.version} #{A} | #{got == want ? "ok   " : "WRONG"} #{name} | expected #{want.inspect} actual #{got.inspect}"
end
post, ann, bob = Post.find(1), Author.find(1), Author.find(2)
t("1a from + delete_all, posts left", [2, 3]) { Post.from(Post.where(spam: true), :posts).delete_all; Post.order(:id).ids }
t("1b from + update_all, posts changed", [1]) { Post.from(Post.where(spam: true), :posts).update_all(title: "z"); Post.where(title: "z").order(:id).ids }
t("1c from + destroy_all, posts left", [2, 3]) { Post.from(Post.where(spam: true), :posts).destroy_all; Post.order(:id).ids }
t("2 merge group", {"new" => 2, "old" => 1}) { Comment.joins(:post).merge(Post.group(:state)).count }
t("3a nested name, enum", [3]) { Comment.joins(post: :author).where(author: {status: "retired"}).order(:id).ids }
t("3b nested name, table", [3]) { Comment.joins(post: :author).where(authors: {status: "retired"}).order(:id).ids }
t("3c nested name, not", [1, 2]) { Comment.joins(post: :author).where.not(author: {status: "retired"}).order(:id).ids }
t("4a distinct count title, score", 3) { Post.select(:title, :score).distinct.count }
t("4b distinct count score, title", 3) { Post.select(:score, :title).distinct.count }
t("5a from(eager_load)", [1, 2, 3]) { Post.from(Post.eager_load(:comments), :posts).order(:id).ids }
t("5b with(eager_load)", 1) { Post.with(top: Post.eager_load(:comments).where(comments: {id: 3})).from("top AS posts").count }
t("6a tuple rewhere", 1) { Seat.where([:shop, :num] => [[1, 1], [1, 2]]).rewhere([:shop, :num] => [[2, 1]]).count }
t("6b tuple merge", 1) { Seat.where([:shop, :num] => [[1, 1], [1, 2]]).merge(Seat.where([:shop, :num] => [[2, 1]])).count }
t("6c one tuple rewhere", 1) { Seat.where([:shop, :num] => [[1, 1]]).rewhere([:shop, :num] => [[2, 1]]).count }
t("6d polymorphic rewhere", [3]) { Tagging.where(taggable: [post, ann]).rewhere(taggable: bob).ids }
t("6e polymorphic one rewhere", [3]) { Tagging.where(taggable: ann).rewhere(taggable: bob).ids }
