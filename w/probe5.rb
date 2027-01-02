require "active_record"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:posts) { |t| t.string :title; t.integer :comments_count, default: 0; t.integer :lock_version, default: 0; t.timestamps null: true }
  create_table(:comments) { |t| t.string :body; t.integer :post_id }
end
RB = ActiveRecord::Rollback
class Post < ActiveRecord::Base; self.locking_column = :none; has_many :comments; end
class Comment < ActiveRecord::Base; belongs_to :post, counter_cache: true, optional: true; end
class NPost < ActiveRecord::Base
  self.table_name = "posts"; self.locking_column = :none
  has_many :comments, -> { order(:id) }, class_name: "NComment", foreign_key: "post_id"
end
class NComment < ActiveRecord::Base
  self.table_name = "comments"; belongs_to :post, class_name: "NPost", counter_cache: :comments_count, optional: true
end
class LPost < ActiveRecord::Base
  self.table_name = "posts"; has_many :comments, class_name: "LComment", foreign_key: "post_id", inverse_of: :post
end
class LComment < ActiveRecord::Base
  self.table_name = "comments"; belongs_to :post, class_name: "LPost", counter_cache: :comments_count, touch: true, optional: true
end
K = { "Post" => [Post, Comment], "NPost" => [NPost, NComment], "LPost" => [LPost, LComment] }
def play(post, kid, ops)
  until ops.empty?
    case ops.shift
    when "u" then post.update!(title: rand.to_s)
    when "c" then kid.create!(post: post)
    when "h" then post.comments.create!
    when "i" then kid.create!(post_id: post.id)
    when "d" then post.comments.reload.last&.destroy!
    when "r" then post.reload
    when "a" then post.increment!(:comments_count)
    when "w" then post.update_columns(comments_count: 1)
    when "s" then post.comments_count = 10
    when "(" then post.class.transaction(requires_new: true) { raise RB if play(post, kid, ops) == "x" }
    when ")" then return ")"
    when "x" then return "x"
    end
  end
end
def balanced?(s)
  n = 0; s.each { |o| n += 1 if o == "("; n -= 1 if o == ")" || o == "x"; return false if n < 0 }; n == 0
end
case ARGV[0]
when "time"
  n = 40_000; q = Post.create!
  f = q.respond_to?(:increment_counter_cache!) ? :increment_counter_cache! : :increment!
  GC.start; gc = GC.stat(:count); t0 = Process.clock_gettime(1)
  Post.transaction { q.update!(title: "a"); n.times { q.public_send(f, "comments_count", 1) }; raise RB }
  puts "40000: #{(Process.clock_gettime(1) - t0).round(2)} s, GC #{GC.stat(:count) - gc}"
when "named"
  T = ->(k = Post, **o, &b) { k.transaction(**o) { b.call; raise RB } }
  S = ->(name, want, &b) { v = begin b.call.inspect rescue "ERROR #{$!.class} #{$!.message[0, 90]}" end; puts "%-66s %-10s wanted %s" % [name, v, want] }
  D = ->(q) { q.changes_to_save["comments_count"] }
  DB = ->(q) { [q.class.where(id: q.id).pick(:comments_count), Comment.where(post_id: q.id).count, q.comments_count] }
  u = ->(q) { q.update!(title: rand.to_s) }
  S.("1a counter, update_columns 1", "[0, 1]") { q = Post.create!; T.() { u.(q); Comment.create!(post: q); q.update_columns(comments_count: 1) }; D.(q) }
  S.("1b 3 counters, update_columns 2", "[0, 2]") { q = Post.create!; T.() { u.(q); 3.times { Comment.create!(post: q) }; q.update_columns(comments_count: 2) }; D.(q) }
  S.("1c counter, savepoint(save, update_columns 1) released", "[0, 1]") { q = Post.create!; T.() { u.(q); Comment.create!(post: q); Post.transaction(requires_new: true) { u.(q); q.update_columns(comments_count: 1) } }; D.(q) }
  S.("1d savepoint(save, counter) released, update_columns 1", "[0, 1]") { q = Post.create!; T.() { Post.transaction(requires_new: true) { u.(q); Comment.create!(post: q) }; q.update_columns(comments_count: 1) }; D.(q) }
  S.("1e update_columns 5, counter", "[0, 5]") { q = Post.create!; T.() { u.(q); q.update_columns(comments_count: 5); Comment.create!(post: q) }; D.(q) }
  S.("2a no inverse, save!, comments.create!, save! (db, real, memory)", "[1, 1, 1]") { q = NPost.new; T.(NPost) { q.save!; q.comments.create! }; q.save!; DB.(q) }
  S.("2b no inverse, new, <<, save! without any rollback", "as main") { q = NPost.new; q.comments << NComment.new; q.save!; DB.(q) }
  S.("2c no inverse, new, <<, rolled back, save!", "as main") { q = NPost.new; q.comments << NComment.new; T.(NPost) { q.save! }; q.save!; DB.(q) }
  S.("2d no inverse, rolled back, <<, save!", "as main") { q = NPost.new; T.(NPost) { q.save! }; q.comments << NComment.new; q.save!; DB.(q) }
  S.("2e no inverse, committed: update!, create!, create!", "[2, 2, 2]") { q = NPost.create!; NPost.transaction { u.(q); q.comments.create!; q.comments.create! }; DB.(q) }
  S.("3a create by id, reload, one more", "[1, 1, 1]") { q = Post.create!; T.() { u.(q); Comment.create!(post_id: q.id); q.reload }; Comment.create!(post: q); DB.(q) }
  S.("3b create, create by id, lock!, create, one more", "[1, 1, 1]") { q = Post.create!; T.() { u.(q); Comment.create!(post: q); Comment.create!(post_id: q.id); q.lock!; Comment.create!(post: q) }; Comment.create!(post: q); DB.(q) }
  S.("3c assigned 10, create by id, reload drops the 10", "nil") { q = Post.create!; T.() { u.(q); q.comments_count = 10; Comment.create!(post_id: q.id); q.reload }; D.(q) }
  S.("3d the same, then one more (db, real, memory)", "[1, 1, 1]") { q = Post.create!; T.() { u.(q); q.comments_count = 10; Comment.create!(post_id: q.id); q.reload }; Comment.create!(post: q); DB.(q) }
  S.("3e counter, increment!, destroy", "[0, 1]") { q = Post.create!; T.() { u.(q); c = Comment.create!(post: q); q.increment!(:comments_count); c.destroy! }; D.(q) }
when "app"
  # value after the rollback, if the application wrote the counter too
  k, kid = K.fetch(ARGV[1])
  (1..5).each do |len|
    %w[u c h d a w ( )].repeated_permutation(len) do |s|
      next unless balanced?(s) && (s & %w[a w]).any?
      want = s.reduce(0) { |v, o| o == "a" ? v + 1 : o == "w" ? 1 : v }
      post = k.create!
      got = begin
        k.transaction { post.update!(title: rand.to_s); play(post, kid, s.dup); raise RB }; post.comments_count
      rescue => e then e.class.name end
      puts [s.join, want, got].join("\t")
    end
  end
when "rnd"
  # longer ones: first the value after update_columns, then the stored counter
  k, kid = K.fetch(ARGV[1]); g = Random.new(7); seen = {}
  { "w" => %w[u c h d w w ( ( ) )], "db" => %w[u c h i d r ( ( ) x] }.each do |mode, ops|
    n = 0
    while n < 3000
      s = Array.new(6 + g.rand(4)) { ops[g.rand(ops.size)] }
      next if !balanced?(s) || seen[[mode, s]] || (mode == "w" && !s.include?("w"))
      seen[[mode, s]] = true; n += 1
      post = k.create!
      pair = begin
        k.transaction { post.update!(title: rand.to_s); play(post, kid, s.dup); raise RB }
        if mode == "w" then [1, post.comments_count]
        else kid.create!(post: post); [kid.where(post_id: post.id).count, k.where(id: post.id).pick(:comments_count)] end
      rescue => e then [0, e.class.name] end
      puts ["#{mode}:#{s.join}", *pair].join("\t")
    end
  end
when "all"
  k, kid = K.fetch(ARGV[1])
  %w[new saved].each do |start|
    (0..ARGV[2].to_i).each do |len|
      %w[u c h i d r s ( ) x].repeated_permutation(len) do |s|
        next unless balanced?(s)
        next if s.include?("s") && len > 4
        post = start == "new" ? k.new : k.create!
        row = begin
          k.transaction { post.save! if start == "new"; play(post, kid, s.dup); raise RB }
          after = post.comments_count
          start == "new" ? post.save! : kid.create!(post: post)
          st = -> { [k.where(id: post.id).pick(:comments_count), kid.where(post_id: post.id).count, post.comments_count] }
          one = st.call; post.comments.create!; [after, *one, *st.call]
        rescue => e then [e.class.name] end
        puts [start + ":" + s.join, *row].join("\t")
      end
    end
  end
end
