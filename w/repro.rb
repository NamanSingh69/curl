# frozen_string_literal: true
require_relative "common"
Author.insert_all([{id: 1, name: "ann", status: 0}, {id: 2, name: "bob", status: 1}])
Post.insert_all([[1, 1, 2, 5, "a", 0, true], [2, 1, 1, 5, "b", 0, false], [3, 2, 1, 7, "b", 1, false], [4, 2, 2, nil, nil, 1, true], [5, 2, 1, nil, "c", nil, true]].map { |r| %i[id author_id editor_id score title status spam].zip(r).to_h })
Comment.insert_all([[1, 1, 1, 0], [2, 1, 2, 0], [3, 2, 3, 0], [4, 3, 1, 1], [5, 3, nil, 2]].map { |r| %i[id post_id score status].zip(r).to_h })
def show(t) = (ActiveRecord::Base.transaction(requires_new: true) { SQL.clear; r = begin; yield; rescue StandardError => e; "#{e.class}: #{e.message.lines.first.strip}"; end; puts "#{A} | #{t}\n      => #{r.inspect[0, 300]}\n      #{SQL.join("\n      ")[0, 700]}"; raise ActiveRecord::Rollback })
puts "== 1 from"
spam = Post.from(Post.where(spam: true), :posts)
show("expected ids, read") { spam.order(:id).ids }
show("delete_all, ids left (expected [2, 3])") { n = spam.delete_all; [n, Post.ids] }
show("update_all, ids changed (expected [1, 4, 5])") { n = spam.update_all(hits: 1); [n, Post.where(hits: 1).ids] }
show("destroy_all, ids left (right)") { spam.destroy_all; Post.ids }
show("touch/increment: update_counters") { spam.update_counters(hits: 1); Post.where(hits: 1).ids }
show("oldest 2, delete_all") { Post.from(Post.order(:id).limit(2), :posts).delete_all; Post.ids }
show("in_batches.delete_all") { spam.in_batches(of: 2).delete_all; Post.ids }
show("distinct_on inside from (guarded)") { Post.from(Post.order(:author_id, :id).distinct_on(:author_id), :posts).delete_all; Post.ids }
show("hint string") { Post.from("posts").where(id: 1).delete_all; Post.ids }
show("has_many owner") { Author.find(1).posts.merge(spam).delete_all; Post.ids }
puts "== 2 merge group"
show("expected") { Post.joins(:comments).group(:status).count }
show("merge(Post.group(:status))") { Comment.joins(:post).merge(Post.group(:status)).count }
show("merge(Post.group('posts.status'))") { Comment.joins(:post).merge(Post.group("posts.status")).count }
show("merge(Post.order(:status))") { Comment.joins(:post).merge(Post.order(:status)).ids }
show("merge(Post.select(:status))") { Comment.joins(:post).merge(Post.select(:status)).to_sql }
show("merge(Post.select(:status).group(:status)) rows") { Comment.joins(:post).merge(Post.select(:status).group(:status)).to_a.size }
show("merge(Post.group(:spam)) only there") { Comment.joins(:post).merge(Post.group(:spam)).count }
show("merge(Post.group(:author_id).having)") { Comment.joins(:post).merge(Post.group(:author_id).having(author_id: 2)).count }
puts "== 3 nested name"
ex = Comment.all.select { |c| c.post.author.status == "off" }.map(&:id)
puts "expected off: #{ex}, on: #{Comment.ids - ex}"
show("authors: off") { Comment.joins(post: :author).where(authors: {status: "off"}).order(:id).ids }
show("author: off") { Comment.joins(post: :author).where(author: {status: "off"}).order(:id).ids }
show("author: on") { Comment.joins(post: :author).where(author: {status: "on"}).order(:id).ids }
show("author: 1") { Comment.joins(post: :author).where(author: {status: 1}).order(:id).ids }
show("author.status dot") { Comment.joins(post: :author).where("author.status" => "off").order(:id).ids }
show("post: {author: off}") { Comment.joins(post: :author).where(post: {author: {status: "off"}}).order(:id).ids }
show("two to one table: author off and editor on") { Comment.joins(post: [:author, :editor]).where(author: {status: "off"}, editor: {status: "on"}).order(:id).ids }
show("expected of that") { Comment.all.select { |c| c.post.author.status == "off" && c.post.editor.status == "on" }.map(&:id) }
show("where.not author off") { Comment.joins(post: :author).where.not(author: {status: "off"}).order(:id).ids }
show("left_joins") { Comment.left_joins(post: :author).where(author: {status: "off"}).order(:id).ids }
show("includes") { Comment.includes(post: :author).where(author: {status: "off"}).order(:id).ids }
show("eager_load") { Comment.eager_load(post: :author).where(author: {status: "off"}).order(:id).map(&:id) }
show("references + scope") { Comment.joins(post: :author).where(author: {status: :off}).count }
show("pluck author.status") { Comment.joins(post: :author).order(:id).pluck("author.status") }
show("pluck authors.status") { Comment.joins(post: :author).order(:id).pluck("authors.status") }
show("group author.status") { Comment.joins(post: :author).group("author.status").count }
show("order author: {name}") { Comment.joins(post: :author).order(author: {name: :desc}).order(:id).ids }
show("direct assoc") { Post.joins(:author).where(author: {status: "off"}).order(:id).ids }
show("update_all author off") { Comment.joins(post: :author).where(author: {status: "off"}).update_all(score: 99); Comment.where(score: 99).order(:id).ids }
show("delete_all author off, left") { Comment.joins(post: :author).where(author: {status: "off"}).delete_all; Comment.order(:id).ids }
puts "== 4 distinct count"
show("rows") { Post.select(:title, :score).distinct.to_a.size }
show("title, score") { Post.select(:title, :score).distinct.count }
show("score, title") { Post.select(:score, :title).distinct.count }
show("count(:all)") { Post.select(:score, :title).distinct.count(:all) }
show("size") { Post.select(:score, :title).distinct.size }
show("pluck size") { Post.distinct.pluck(:title, :score).size }
puts "== 5 eager_load inside from / with"
show("inner rows") { Post.eager_load(:comments).order(:id).limit(2).map(&:id) }
show("from it") { Post.from(Post.eager_load(:comments).order(:id).limit(2), :posts).order(:id).map(&:id) }
show("from it, count, sum") { q = Post.from(Post.eager_load(:comments), :posts); [q.count, q.sum(:score), Post.count, Post.sum(:score)] }
show("with it") { Post.with(top: Post.eager_load(:comments).where(comments: {score: 1})).from("top AS posts").count }
show("with includes it") { Post.with(top: Post.includes(:author).where(authors: {name: "ann"})).from("top AS posts").count }
show("with_recursive eager limit") { Post.with(top: Post.eager_load(:comments).order(:id).limit(2)).from("top AS posts").count }
