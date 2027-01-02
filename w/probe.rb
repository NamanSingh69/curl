require "active_record"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:blogs) { |t| t.string :title; t.integer :posts_count, default: 0 }
  create_table(:posts) { |t| t.string :title; t.integer :blog_id; t.integer :comments_count, default: 0; t.integer :nil_count; t.integer :lock_version, default: 0; t.timestamps null: true }
  create_table(:comments) { |t| t.string :body; t.integer :post_id }
end
RB = ActiveRecord::Rollback
class Blog < ActiveRecord::Base; has_many :posts; end
class Post < ActiveRecord::Base
  self.locking_column = :none
  belongs_to :blog, counter_cache: true, optional: true
  has_many :comments
  attr_accessor :retry_it
  after_rollback { if retry_it then self.retry_it = false; Comment.create!(post: self) end }
end
class Comment < ActiveRecord::Base; belongs_to :post, counter_cache: true, optional: true; end
# has_many whose inverse is not detected
class NPost < ActiveRecord::Base
  self.table_name = "posts"; self.locking_column = :none
  has_many :comments, -> { order(:id) }, class_name: "NComment", foreign_key: "post_id"
end
class NComment < ActiveRecord::Base
  self.table_name = "comments"
  belongs_to :post, class_name: "NPost", counter_cache: :comments_count, optional: true
end
class LPost < ActiveRecord::Base
  self.table_name = "posts"; has_many :comments, class_name: "LComment", foreign_key: "post_id", inverse_of: :post
  after_touch { }
end
class LComment < ActiveRecord::Base
  self.table_name = "comments"; belongs_to :post, class_name: "LPost", counter_cache: :comments_count, touch: true, optional: true
end
class ZPost < ActiveRecord::Base
  self.table_name = "posts"; self.locking_column = :none; alias_attribute :cnt, :nil_count
  has_many :comments, class_name: "ZComment", foreign_key: "post_id", inverse_of: :post
end
class ZComment < ActiveRecord::Base
  self.table_name = "comments"; belongs_to :post, class_name: "ZPost", counter_cache: :cnt, optional: true
end

def report(name, post, col = "comments_count")
  db = post.class.where(id: post.id).pick(col).to_i; real = Comment.where(post_id: post.id).count
  puts "%-46s %s db=%d real=%d mem=%s dirty=%s" % [name, db == real ? (post[col].to_i == db ? "ok   " : "MEM  ") : "WRONG", db, real, post[col].inspect, post.changes_to_save[col].inspect]
end
S = ->(name, col = "comments_count", &b) { begin; report(name, b.call, col); rescue => e; puts "%-46s ERROR %s %s" % [name, e.class, e.message[0, 120]]; end }
T = ->(k = Post, **o, &b) { k.transaction(**o) { b.call; raise RB } }

S.("new owner, save again") { q = Post.new; q.comments.build; T.() { q.save! }; q.save!; q }
S.("saved owner, create again") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q) }; Comment.create!(post: q); q }
S.("owner not saved, after rollback") { q = Post.create!; T.() { Comment.create!(post: q) }; q }
S.("owner saved after the child, after rollback") { q = Post.create!; T.() { Comment.create!(post: q); q.update!(title: "a") }; q }
S.("owner saved outside rolled back savepoint") { q = nil; Post.transaction { q = Post.create!; T.(requires_new: true) { Comment.create!(post: q) } }; q }
S.("same, comment created again") { q = nil; Post.transaction { q = Post.create!; T.(requires_new: true) { Comment.create!(post: q) }; Comment.create!(post: q) }; q }
S.("same, then outer rollback, save again") { q = Post.new; T.() { q.save!; T.(requires_new: true) { Comment.create!(post: q) }; Comment.create!(post: q) }; q.save!; q }
S.("no inverse: new owner, comments.create!, save") { q = NPost.new; T.(NPost) { q.save!; q.comments.create! }; q.save!; q }
S.("no inverse: new owner, build, save again") { q = NPost.new; q.comments.build; T.(NPost) { q.save! }; q.save!; q }
S.("no inverse: new owner, build, 3 times") { q = NPost.new; q.comments.build; 2.times { T.(NPost) { q.save! } }; q.save!; q }
S.("no inverse: saved owner, create! again") { q = NPost.create!; T.(NPost) { q.update!(title: "a"); q.comments.create! }; q.comments.create!; q }
S.("no inverse: saved, <<, then belongs_to") { q = NPost.create!; T.(NPost) { q.update!(title: "a"); q.comments << NComment.new }; NComment.create!(post: q); q }
S.("reload after create by id, create again") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post_id: q.id); q.reload }; Comment.create!(post: q); q }
S.("create by id, reload, create, create again") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); Comment.create!(post_id: q.id); q.reload; Comment.create!(post: q) }; Comment.create!(post: q); q }
S.("create by id, lock!, create again") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post_id: q.id); q.lock!; Comment.create!(post: q) }; Comment.create!(post: q); q }
S.("two instances, create again") { q = Post.create!; o = Post.find(q.id); T.() { q.update!(title: "a"); Comment.create!(post: q); Comment.create!(post: o) }; Comment.create!(post: q); q }
S.("owner's after_rollback creates again") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); q.retry_it = true }; q }
S.("  and then one more") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); q.retry_it = true }; Comment.create!(post: q); q }
S.("after_rollback, savepoint, one more") { q = Post.create!; Post.transaction { T.(requires_new: true) { q.update!(title: "a"); Comment.create!(post: q); q.retry_it = true }; Comment.create!(post: q) }; q }
S.("lock + touch, savepoint released") { q = LPost.new; T.(LPost) { LPost.transaction(requires_new: true) { q.save!; LComment.create!(post: q) }; LComment.create!(post: q) }; q.save!; LComment.create!(post: q); q }
S.("lock + touch, saved owner") { q = LPost.create!; T.(LPost) { q.update!(title: "a"); LComment.create!(post: q) }; LComment.create!(post: q); q.update!(title: "b"); q }
S.("nil counter, alias, new", "nil_count") { q = ZPost.new; q.comments.build; T.(ZPost) { q.save! }; puts "   after rollback #{q.nil_count.inspect}"; q.save!; q }
S.("nil counter, alias, saved", "nil_count") { q = ZPost.create!; T.(ZPost) { q.update!(title: "a"); ZComment.create!(post: q) }; puts "   after rollback #{q.nil_count.inspect} #{q.changes_to_save}"; ZComment.create!(post: q); q }
S.("counter not selected") { q = Post.select(:id, :title).find(Post.create!.id); T.() { q.update!(title: "a"); Comment.create!(post: q) }; Post.find(q.id) }
S.("clone in the transaction") { q = Post.create!; c = nil; T.() { q.update!(title: "a"); Comment.create!(post: q); c = q.clone }; Comment.create!(post: q); puts "   clone #{c.comments_count} #{c.changes_to_save}"; q }
S.("dup in the transaction") { q = Post.create!; c = nil; T.() { q.update!(title: "a"); Comment.create!(post: q); c = q.dup }; c.save!; Comment.create!(post: c); c }
S.("destroyed owner") { q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); q.destroy! }; Comment.create!(post: q); q }
S.("move to another owner, again") { a = Post.create!; b = Post.create!; c = Comment.create!(post: a); T.() { b.update!(title: "x"); c.update!(post: b) }; c.update!(post: b); report("   old owner", a); b }
S.("nullify by delete, again") { q = Post.create!; c = Comment.create!(post: q); q.comments.load; T.() { q.update!(title: "a"); q.comments.delete(c) }; q.comments.reset; q.comments.delete(Comment.find(c.id)); q }
S.("nullify, add again, rollback, one more") { q = Post.create!; c = q.comments.create!; T.() { q.update!(title: "a"); q.comments.delete(c); q.comments << c }; Comment.create!(post: q); q }
S.("nullify, owner not saved, rollback") { q = Post.create!; c = q.comments.create!; T.() { q.comments.delete(c) }; puts "   comment.post_id #{c.post_id.inspect}"; q }
puts "counter of a counter"
b = Blog.new; q = Post.new(blog: b); q.comments.build; 2.times { T.() { q.save! } }; q.save!
puts "   blog #{b.reload.posts_count} post #{q.reload.comments_count}"
puts "application values (wanted in brackets)"
D = ->(q) { q.changes_to_save["comments_count"].inspect }
q = Post.create!; T.() { q.update!(title: "a"); q.increment!(:comments_count) }; puts "   increment! only [0, 1]: #{D.(q)}"
q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); q.increment!(:comments_count) }; puts "   counter, then increment! [0, 1]: #{D.(q)}"
Comment.create!(post: q); puts "   then one comment created: db #{q.reload.comments_count}, wanted 2"
q = Post.create!; T.() { q.update!(title: "a"); q.increment!(:comments_count); Comment.create!(post: q) }; puts "   increment!, then counter [0, 1]: #{D.(q)}"
q = Post.create!; T.() { q.update!(title: "a"); Comment.create!(post: q); q.update_columns(comments_count: 1) }; puts "   counter, update_columns same value [0, 1]: #{D.(q)}"
q = Post.create!; T.() { q.update!(title: "a"); 3.times { Comment.create!(post: q) }; q.update_columns(comments_count: 2) }; puts "   3 counters, update_columns 2 [0, 2]: #{D.(q)}"

# every short sequence of operations
K = { Post => Comment, NPost => NComment, LPost => LComment }
def play(post, kid, ops)
  until ops.empty?
    case ops.shift
    when "u" then post.update!(title: rand.to_s)
    when "c" then kid.create!(post: post)
    when "h" then post.comments.create!
    when "i" then kid.create!(post_id: post.id)
    when "d" then post.comments.reload.last&.destroy!
    when "r" then post.reload
    when "(" then post.class.transaction(requires_new: true) { raise RB if play(post, kid, ops) == "x" }
    when ")" then return ")"
    when "x" then return "x"
    end
  end
end
def balanced?(s)
  n = 0; s.each { |o| n += 1 if o == "("; n -= 1 if o == ")" || o == "x"; return false if n < 0 }; n == 0
end
K.each do |k, kid|
  %w[new saved].each do |start|
    bad = []; mem = []; err = Hash.new { |h, e| h[e] = [] }; n = 0
    (0..4).each do |len|
      %w[u c h i d r ( ) x].repeated_permutation(len) do |s|
        next unless balanced?(s)
        n += 1
        post = start == "new" ? k.new : k.create!
        begin
          k.transaction { post.save! if start == "new"; play(post, kid, s.dup); raise RB }
          start == "new" ? post.save! : kid.create!(post: post)
          db = k.where(id: post.id).pick(:comments_count); real = kid.where(post_id: post.id).count
          bad << "#{s.join}:#{db}/#{real}" if db != real
          mem << "#{s.join}:#{post.comments_count}/#{db}" if db == real && post.comments_count != db && !s.include?("i")
        rescue => e
          err[e.class.name + " " + e.message[0, 70]] << s.join
        end
      end
    end
    puts "ALL #{k} #{start}: #{n} sequences, database wrong #{bad.size}, only memory wrong #{mem.size}"
    puts "   db:  #{bad.first(14).join(" ")}"; puts "   mem: #{mem.first(14).join(" ")}"
    err.each { |m, l| puts "   err #{l.size} #{m}: #{l.first(4).join(" ")}" }
    File.write("bad-#{ENV["L"]}-#{k}-#{start}", bad.map { |x| x + "\n" }.join)
  end
end
puts "time of increments in one transaction"
[2_000, 10_000, 40_000].each do |n|
  q = Post.create!
  f = q.respond_to?(:increment_counter_cache!) ? :increment_counter_cache! : :increment!
  GC.start; gc = GC.stat(:count); roll = 0
  t0 = Process.clock_gettime(1)
  Post.transaction { q.update!(title: "a"); n.times { q.public_send(f, "comments_count", 1) }; roll = Process.clock_gettime(1); raise RB }
  t1 = Process.clock_gettime(1)
  puts "   #{n}: #{(roll - t0).round(3)} s, rollback #{((t1 - roll) * 1000).round(1)} ms, GC runs #{GC.stat(:count) - gc}"
end
q = Post.create!; Post.transaction { q.update!(title: "a"); 1000.times { Comment.create!(post: q) } }
puts "writes kept after commit: #{q.instance_variable_get(:@_write_log)&.send(:writes)&.size.inspect}"
