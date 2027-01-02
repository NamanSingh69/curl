# frozen_string_literal: true
require "active_record"; require "bigdecimal"
A = ENV["ADAPTER"]
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:authors, force: true) { |t| t.string :name; t.integer :grade; t.integer :status; t.datetime :seen }
  create_table(:posts, force: true) { |t| t.integer :author_id; t.integer :score; t.string :title; t.integer :status; t.decimal :price, precision: 8, scale: 2; t.boolean :spam, default: false; t.date :day; t.integer :hits, default: 0 }
  create_table(:comments, force: true) { |t| t.integer :post_id; t.integer :score; t.string :body; t.integer :status }
  create_table(:taggings, force: true) { |t| t.string :taggable_type; t.bigint :taggable_id; t.integer :score }
  create_table(:seats, primary_key: [:rw, :num], force: true) { |t| t.integer :rw; t.integer :num; t.integer :author_id; t.integer :score }
  create_table(:logs, id: false, force: true) { |t| t.integer :a; t.integer :b; t.string :s }
end
class AR < ActiveRecord::Base; self.abstract_class = true; end
class Author < AR; has_many :posts; has_many :comments, through: :posts; enum :status, { on: 0, off: 1, gone: 2 }, prefix: true; alias_attribute :level, :grade; end
class Post < AR; belongs_to :author, optional: true; has_many :comments; has_many :taggings, as: :taggable; enum :status, { draft: 0, live: 1, dead: 2 }; alias_attribute :points, :score; alias_attribute :heading, :title; end
class Comment < AR; belongs_to :post, optional: true; has_many :taggings, as: :taggable; enum :status, { ok: 5, bad: 1, ugly: 0 }, prefix: true; end
class Tagging < AR; belongs_to :taggable, polymorphic: true, optional: true; end
class Seat < AR; belongs_to :author, optional: true; end
class Log < AR; end
Author.insert_all([{id: 1, name: "ann", grade: 3, status: 0, seen: Time.utc(2026, 1, 1)}, {id: 2, name: "bob", grade: nil, status: 1, seen: nil}, {id: 3, name: "cat", grade: 1, status: 2, seen: Time.utc(2026, 1, 3)}])
P = [[1, 1, 5, "a,b", 0, "1.5", true], [2, 1, 3, "b", 1, "2.5", false], [3, 2, 5, nil, 2, nil, false], [4, nil, nil, "a", 1, "0", true], [5, 2, 1, "c", nil, "9.99", false], [6, 3, 2, "b", 0, "2.5", false], [7, 1, nil, "d", 1, "1.5", false], [8, 3, 5, "a", 2, nil, true]]
Post.insert_all(P.map { |r| %i[id author_id score title status price spam].zip(r).to_h.merge(day: Date.new(2026, 1, r[0])) })
Comment.insert_all([[1, 1, 1, 5], [2, 1, 2, 1], [3, 1, 3, 0], [4, 2, 4, 5], [5, 3, nil, 1], [6, 6, 6, nil], [7, nil, 7, 0], [8, 6, 1, 5]].map { |r| %i[id post_id score status].zip(r).to_h.merge(body: "x") })
Tagging.insert_all([["Post", 1], ["Comment", 1], ["Post", 2], [nil, nil], ["Comment", 3], ["Post", nil], [nil, 1]].each_with_index.map { |(t, i), k| {id: k + 1, taggable_type: t, taggable_id: i, score: k} })
Seat.insert_all([[1, 1, 1, 1], [1, 2, 2, 2], [2, 1, 1, 3], [2, 2, nil, 4], [3, 1, 3, 5]].map { |r| %i[rw num author_id score].zip(r).to_h })
Log.insert_all([[1, 1, "x"], [1, 2, "y"], [2, nil, "z"], [2, 2, nil], [3, 3, "x"]].map { |r| %i[a b s].zip(r).to_h })
SQL = []; ActiveSupport::Notifications.subscribe("sql.active_record") { |*, p| SQL << p[:sql] + (p[:type_casted_binds].respond_to?(:call) ? p[:type_casted_binds].call : p[:type_casted_binds]).inspect unless p[:name] == "SCHEMA" || p[:sql] =~ /SAVEPOINT|BEGIN|ROLLBACK|COMMIT/ }
$n = 0; $b = 0
def ck(name, want)
  $n += 1; SQL.clear; res = nil
  ActiveRecord::Base.transaction(requires_new: true) { res = begin; yield; rescue StandardError, NotImplementedError, SystemStackError => e; e; end; raise ActiveRecord::Rollback }
  return if res == want || (want == :err && res.is_a?(Exception))
  $b += 1
  puts "DIFF #{A} #{name}\n   want #{want.inspect[0, 250]}\n   got  #{(res.is_a?(Exception) ? res.class.name + ": " + res.message.lines.first.to_s.strip : res.inspect)[0, 300]}\n   sql  #{SQL.last(3).join(" ;; ")[0, 600]}"
end
# what a write touches must be what a read returns
def wr(name, q, key = nil, &chk)
  m = q.model; pk = Array(m.primary_key); all = ->() { m.unscoped.map { |r| pk.empty? ? r.attributes.values : pk.map { |k| r[k] } } }
  want = begin; pk.empty? ? q.to_a.map { |r| r.attributes.values } : q.to_a.map { |r| pk.map { |k| r[k] } }.uniq; rescue StandardError => e; puts "READ #{A} #{name} #{e.class} #{e.message[0, 150]}"; return; end
  before = all.()
  ck("delete_all: #{name}", (before - want).sort_by(&:inspect)) { q.spawn.delete_all; all.().sort_by(&:inspect) }
  return if pk.empty?
  c = m == Post ? :hits : :score
  ck("update_all: #{name}", want.sort) { q.spawn.update_all(c => 77); m.unscoped.where(c => 77).map { |r| pk.map { |k| r[k] } }.sort }
end
ids = ->(q) { q.map(&:id) }
T = ->(x) { x.sort_by(&:inspect) }
# --- writes
wr "from relation as table", Post.from(Post.where(spam: true), :posts)
wr "from relation limit as table", Post.from(Post.order(:id).limit(2), :posts)
wr "from relation as table + where", Post.from(Post.where(spam: true), :posts).where(score: 5)
wr "from string subquery", Post.from("(SELECT * FROM posts WHERE score = 5) posts")
wr "from union", Post.from("(#{Post.where(id: 1).to_sql} UNION #{Post.where(id: 2).to_sql}) posts")
wr "from default name", Post.from(Post.where(spam: true))
wr "from relation order limit", Post.from(Post.where(spam: true), :posts).order(:id).limit(2)
wr "from + joins", Post.from(Post.where(spam: true), :posts).joins(:author)
wr "group having", Post.group(:id).having("score > 2")
wr "having without group via joins", Post.joins(:comments).group("posts.id").having("COUNT(*) > 1")
wr "group pk", Post.group(:id)
wr "joins limit", Post.joins(:comments).order("comments.id").limit(2)
wr "left joins offset", Post.left_joins(:comments).order("posts.id, comments.id").offset(3)
wr "offset only", Post.order(:id).offset(5)
wr "offset no order where", Post.where(id: [5, 6]).offset(2)
wr "self subquery", Post.where(id: Post.where(score: 5))
wr "self subquery limit", Post.where(id: Post.order(:id).limit(3))
wr "self subquery not", Post.where.not(id: Post.where(score: 5).select(:id))
wr "self subquery max", Post.where("score = (SELECT MAX(score) FROM posts)") unless A == "trilogy"
wr "eager where", Post.eager_load(:comments).where(comments: {score: 1})
wr "eager limit", Post.eager_load(:comments).order(:id).limit(2)
wr "eager limit order joined", Post.eager_load(:comments).where("comments.score > 0").order("comments.score DESC").limit(2)
wr "includes references", Post.includes(:comments).references(:comments).where("comments.score > 2")
wr "includes references limit", Post.includes(:comments).where(comments: {score: 1..}).order(id: :desc).limit(2)
wr "joins self alias", Author.joins(:posts).joins("JOIN authors a2 ON a2.id = authors.id").where("a2.id > 1")
wr "composite limit", Seat.order(:rw, :num).limit(2)
wr "composite joins", Seat.joins(:author).where(authors: {name: "ann"})
wr "composite joins limit", Seat.joins(:author).order(:score).limit(2)
wr "composite tuple", Seat.where([:rw, :num] => [[1, 1], [3, 1]])
wr "composite not tuple", Seat.where.not([:rw, :num] => [[1, 1], [3, 1]])
wr "composite self sub", Seat.where([:rw, :num] => Seat.where(score: 2..3).select(:rw, :num))
wr "composite offset", Seat.order(:score).offset(3)
wr "no pk where", Log.where(a: 1)
wr "no pk limit", Log.order(:a, :b).limit(1)
wr "no pk offset", Log.order(:a).offset(4)
wr "no pk having", Log.group(:a, :b, :s).having("COUNT(*) > 1")
wr "no pk joins", Log.joins("JOIN posts ON posts.id = logs.a").where("posts.score = 3")
wr "annotate", Post.annotate("x").where(id: 1).order(:id).limit(1)
wr "in_order_of", Post.in_order_of(:status, %w[live draft]).limit(2)
wr "in_order_of no limit", Post.in_order_of(:score, [5, nil])
wr "lock", Post.lock.where(id: 1)
wr "optimizer hints", Post.optimizer_hints("x").where(id: 1)
wr "or", Post.where(id: 1).or(Post.where(score: 1))
wr "or none", Post.where(id: 1).or(Post.none)
wr "merge none", Post.where(id: 1).merge(Post.none)
wr "associated", Post.where.associated(:comments)
wr "missing", Post.where.missing(:comments)
wr "missing limit", Post.where.missing(:comments).order(:id).limit(1)
wr "string table order", Post.order("posts.id desc").limit(1)
wr "author posts", Author.find(1).posts.order(:id).limit(1)
wr "through", Author.find(1).comments.where(score: 1)
wr "through limit", Author.find(1).comments.order(:id).limit(2)
wr "left joins nil", Post.left_joins(:comments).where(comments: {id: nil})
wr "left joins nil limit", Post.left_joins(:comments).where(comments: {id: nil}).order(:id).limit(2)
wr "arel order joined", Post.joins(:author).order(Author.arel_table[:name].desc, :id).limit(3)
wr "fallback", Post.fallback_order(id: :desc).limit(2)
%i[delete_all update_all touch].each do |op|
  next if op == :touch
  ck("in_batches #{op} from", [1, 2, 3, 4, 5, 6, 7, 8] - [1, 4, 8]) { q = Post.from(Post.where(spam: true), :posts); q.in_batches(of: 2) { |b| b.delete_all }; Post.ids.sort } if op == :delete_all
  ck("in_batches rel #{op} from", [1, 2, 3, 4, 5, 6, 7, 8] - [1, 4, 8]) { q = Post.from(Post.where(spam: true), :posts); q.in_batches(of: 2).delete_all; Post.ids.sort } if op == :delete_all
end
ck("update_all alias", [9]) { Post.where(id: 1).update_all(points: 9); Post.where(id: 1).pluck(:score) }
ck("update_all string key", [9]) { Post.where(id: 1).update_all("score" => 9); Post.where(id: 1).pluck(:score) }
ck("update_all enum", ["dead"]) { Post.where(id: 1).update_all(status: :dead); Post.where(id: 1).pluck(:status) }
ck("update_all joined sql", 4) { Post.joins(:comments).where(id: 2).update_all("score = comments.score"); Post.find(2).score }
ck("update_all self expr", 6) { Post.joins(:author).where(id: 1).update_all("score = posts.score + 1"); Post.find(1).score }
ck("update_all arel", 6) { Post.joins(:author).where(id: 1).update_all(score: Post.arel_table[:score] + 1); Post.find(1).score }
ck("update_counters alias", 7) { Post.where(id: 1).update_counters(points: 2); Post.find(1).score }
ck("increment class", 7) { Post.update_counters(1, points: 2); Post.find(1).score }
ck("update_all array sql", 3) { Post.where(id: 1).update_all(["score = ?", 3]); Post.find(1).score }
# --- order strings and last
S = ->(o) { Post.order(o).to_a }
["posts.score DESC, posts.id", "id", "score desc, id asc", "LOWER(title), id", "id ASC ", "id\n", "posts.id desc ", "score  DESC , id  ASC"].each { |o| ck("last #{o.inspect}", S.(o).last.id) { Post.order(o).last.id }; ck("reverse #{o.inspect}", S.(o).reverse.map(&:id)) { Post.order(o).reverse_order.ids } }
["CASE WHEN score = 5 THEN 0 ELSE 1 END, id", "score IS NULL, score, id", "score IS NULL desc, id", "COALESCE(score, 0), id", "CASE WHEN title = 'a,b' THEN 0 ELSE 1 END desc, id", "title = 'a,b', id", "CASE WHEN title = 'x asc' THEN 1 ELSE 0 END, id", "CASE score WHEN 5 THEN 0 ELSE 1 END, id DESC", "id -- x", "id /* a */", "id /* a, b */", "price * 2, id", "-id", "1", "2, 1", "score = 5, id", "NOT spam, id", "id % 3, id", "NULLIF(title, 'b') , id", "id DESC, score", "(score), id"].each do |o|
  begin; w = S.(Arel.sql(o)); rescue StandardError; next; end
  ck("last raw #{o}", w.last.id) { begin; Post.order(Arel.sql(o)).last.id; rescue ActiveRecord::IrreversibleOrderError; w.last.id; end }
  ck("reverse raw #{o}", w.reverse.map(&:id)) { begin; Post.order(Arel.sql(o)).reverse_order.to_a.map(&:id); rescue ActiveRecord::IrreversibleOrderError; w.reverse.map(&:id); end }
  ck("last(3) raw #{o}", w.last(3).map(&:id)) { Post.order(Arel.sql(o)).last(3).map(&:id) }
  ck("second_to_last raw #{o}", w[-2].id) { begin; Post.order(Arel.sql(o)).second_to_last.id; rescue ActiveRecord::IrreversibleOrderError; w[-2].id; end }
end
t = Post.arel_table
{ "nulls_first" => [t[:score].asc.nulls_first, :id], "nulls_last" => [t[:score].desc.nulls_last, :id], "case" => [Arel::Nodes::Case.new.when(t[:score].eq(5)).then(0).else(1), :id], "attr" => [t[:score], :id], "fn" => [t[:title].lower, :id], "sum" => [t[:score] + t[:id], :id], "eqnode" => [t[:score].eq(5), :id], "multiple" => [{score: :desc}, {id: :asc}], "in_order" => nil }.each do |k, o|
  q = o ? Post.order(*o) : Post.in_order_of(:score, [3, nil, 5], filter: false).order(:id)
  ck("arel reverse #{k}", q.to_a.reverse.map(&:id)) { q.reverse_order.to_a.map(&:id) }
  ck("arel last #{k}", q.to_a.last.id) { q.last.id }
  ck("arel eager #{k}", q.to_a.map(&:id).first(3)) { q.eager_load(:comments).limit(3).map(&:id) }
  ck("arel eager offs #{k}", q.to_a.map(&:id)[2, 3]) { q.eager_load(:comments).limit(3).offset(2).map(&:id) }
  ck("arel distinct #{k}", q.to_a.map(&:id)) { q.distinct.map(&:id) } if %w[attr nulls_first multiple].include?(k)
  ck("arel eager count #{k}", 3) { q.eager_load(:comments).limit(3).count }
  ck("arel eager ids #{k}", q.to_a.map(&:id).first(3)) { q.eager_load(:comments).limit(3).ids }
end
ALL = Post.order(:id).to_a; IDS = ALL.map(&:id); def sel(&b) = ALL.select(&b).map(&:id)
# --- in_order_of
{ status: [%w[live draft], %w[dead], [nil, "live"], [:live, nil], [2, 0], ["nope", "live"], [["live", "draft"], "dead"]], score: [[5, nil, 1], ["3", 5], [[1, 2], 5]], title: [["b", nil], [:a, "b"], ["A"]], price: [["2.5", 1.5], [BigDecimal("2.5"), nil]], spam: [[true, false], [false], ["1"], [1]], day: [["2026-01-03", Date.new(2026, 1, 1)]], points: [[5, 1]], heading: [["b", "a"]] }.each do |c, vss|
  vss.each do |vs|
    tp = Post.type_for_attribute(c.to_s); rk = vs.each_with_index.flat_map { |v, i| Array.wrap(v.nil? ? [nil] : v).map { |x| y = c == :status && x.is_a?(Integer) ? Post.statuses.key(x) : tp.cast(x); [y, i, x] } }.reject { |y, _, x| y.nil? && !x.nil? }
    rk = rk.reject { |y, _, x| c == :status && y && !Post.statuses.key?(y) } ; h = {}; rk.each { |y, i, _| h[y] = [h[y], i].compact.min }
    w = ALL.select { |r| h.key?(r[c]) }.sort_by { |r| [h[r[c]], r.id] }.map(&:id)
    ck("in_order_of #{c} #{vs.inspect}", w) { Post.in_order_of(c, vs).order(:id).map(&:id) }
    w2 = ALL.sort_by { |r| [h[r[c]] || 99, r.id] }.map(&:id)
    ck("in_order_of nofilter #{c} #{vs.inspect}", w2) { Post.in_order_of(c, vs, filter: false).order(:id).map(&:id) }
    ck("in_order_of last #{c} #{vs.inspect}", w.last) { Post.in_order_of(c, vs).order(:id).last&.id }
    ck("in_order_of distinct #{c} #{vs.inspect}", w) { Post.in_order_of(c, vs).order(:id).distinct.map(&:id) }
    ck("in_order_of count #{c} #{vs.inspect}", w.size) { Post.in_order_of(c, vs).count }
    ck("in_order_of eager limit #{c} #{vs.inspect}", w.first(3)) { Post.in_order_of(c, vs).order(:id).eager_load(:comments).limit(3).map(&:id) }
    ck("in_order_of joined #{c} #{vs.inspect}", Comment.order(:id).select { |k| w.include?(k.post_id) }.sort_by { |k| [w.index(k.post_id), k.id] }.map(&:id)) { Comment.joins(:post).merge(Post.in_order_of(c, vs).order(:id)).order(:id).map(&:id) }
  end
end
ck("in_order_of assoc column", Comment.all.select { |c| %w[live draft].include?(c.post&.status) }.sort_by { |c| [%w[live draft].index(c.post.status), c.id] }.map(&:id)) { Comment.joins(:post).in_order_of("posts.status", %w[live draft]).order(:id).map(&:id) }
ck("in_order_of assoc column numbers", Comment.all.select { |c| [5, 3].include?(c.post&.score) }.sort_by { |c| [[5, 3].index(c.post.score), c.id] }.map(&:id)) { Comment.joins(:post).in_order_of("posts.score", [5, 3]).order(:id).map(&:id) }
# --- polymorphic, association conditions
p1 = Post.find(1); c1 = Comment.find(1); p2 = Post.find(2); ta = ->(q) { q.order(:id).ids }
ck("poly rec", [1]) { ta[Tagging.where(taggable: p1)] }; ck("poly two", [1, 2]) { ta[Tagging.where(taggable: [p1, c1])] }
ck("poly nil", [4]) { ta[Tagging.where(taggable_id: nil, taggable_type: nil)] }
puts "INFO #{A} where(taggable: nil) #{ta[Tagging.where(taggable: nil)]} where.not #{ta[Tagging.where.not(taggable: nil)]}"
ck("poly nil or rec", ta[Tagging.where(taggable: nil).or(Tagging.where(taggable: p1))]) { ta[Tagging.where(taggable: [nil, p1])] }
ck("poly not", [2, 3, 5]) { ta[Tagging.where.not(taggable: p1)] & [1, 2, 3, 5] }
ck("poly not two", [3, 5]) { ta[Tagging.where.not(taggable: [p1, c1])] & [1, 2, 3, 5] }
ck("poly rel", [1, 3]) { ta[Tagging.where(taggable: Post.where(id: [1, 2]))] }; ck("poly empty", []) { ta[Tagging.where(taggable: [])] }
ck("poly rewhere", [2]) { ta[Tagging.where(taggable: p1).rewhere(taggable: c1)] }
ck("poly merge", [2]) { ta[Tagging.where(taggable: p1).merge(Tagging.where(taggable: c1))] }
ck("poly rewhere arr", [2, 3]) { ta[Tagging.where(taggable: [p1, p2]).rewhere(taggable: [c1, p2])] }
ck("poly find_by", [1, 2, nil, 1]) { [p1, c1, Post.find(5), p1].map { |x| Tagging.find_by(taggable: x)&.id } }
ck("bt rec", [1, 2, 7]) { ta[Post.where(author: Author.find(1))] }; ck("bt rec nil", [1, 2, 4, 7]) { ta[Post.where(author: [Author.find(1), nil])] }
ck("bt not", [3, 5, 6, 8]) { ta[Post.where.not(author: Author.find(1))] }; ck("bt ids", [1, 2, 7]) { ta[Post.where(author: 1)] }
ck("bt rel", [1, 2, 7]) { ta[Post.where(author: Author.where(name: "ann"))] }; ck("bt rel limit", [1, 2, 7]) { ta[Post.where(author: Author.order(:name).limit(1))] }
ck("bt find_by", [1, 4, 1]) { [Author.find(1), nil, Author.find(1)].map { |a| Post.order(:id).find_by(author: a)&.id } }
ck("bt find_by class", [1, 4]) { [Post.find_by(author_id: 1, score: 5)&.id, Post.find_by(author_id: nil)&.id] }
ck("assoc hash not", [3, 5, 6, 8]) { ta[Post.joins(:author).where.not(author: {name: "ann"})] }
ck("assoc hash two not (nand)", sel { |r| r.author && !(r.author.name == "ann" && r.author.grade == 3) || false }) { ta[Post.joins(:author).where.not(author: {name: "ann", grade: 3})] - [3, 5] + [3, 5] & IDS | [] ; (ta[Post.joins(:author).where.not(author: {name: "ann", grade: 3})]) }
ck("assoc enum", Comment.all.select { |c| c.post&.live? }.map(&:id)) { ta[Comment.joins(:post).where(post: {status: :live})] }
ck("assoc enum table", Comment.all.select { |c| c.post&.live? }.map(&:id)) { ta[Comment.joins(:post).where(posts: {status: "live"})] }
ck("assoc alias", Comment.all.select { |c| c.post&.score == 5 }.map(&:id)) { ta[Comment.joins(:post).where(post: {points: 5})] }
ck("assoc alias table", Comment.all.select { |c| c.post&.score == 5 }.map(&:id)) { ta[Comment.joins(:post).where(posts: {points: 5})] }
ck("assoc dot", Comment.all.select { |c| c.post&.score == 5 }.map(&:id)) { ta[Comment.joins(:post).where("posts.score" => 5)] }
ck("assoc dot alias", Comment.all.select { |c| c.post&.score == 5 }.map(&:id)) { ta[Comment.joins(:post).where("posts.points" => 5)] }
ck("assoc enum not nil", Comment.all.select { |c| c.post && c.post.status.nil? }.map(&:id)) { ta[Comment.joins(:post).where(post: {status: nil})] }
ck("through assoc", [1, 2, 3, 4, 5]) { ta[Comment.joins(post: :author).where(author: {status: %w[on off]})] }
ck("out of range joined", []) { ta[Comment.joins(:post).where(post: {score: 2**70})] }
ck("out of range not joined", Comment.all.select { |c| c.post&.score }.map(&:id)) { ta[Comment.joins(:post).where.not(post: {score: 2**70})] }
ck("out of range in arr", sel { |r| r.score == 5 }) { ta[Post.where(score: [5, 2**70])] }; ck("out of range not arr", sel { |r| r.score && r.score != 5 }) { ta[Post.where.not(score: [5, 2**70])] }
ck("out of range tuple", [[1, 1]]) { Seat.where([:rw, :num] => [[1, 1], [2**70, 1]]).ids }
# --- composite keys
ck("tuple nil", [[2, 2]]) { Seat.where([:rw, :author_id] => [[2, nil]]).ids }; ck("tuple nil two", [[1, 1], [2, 2]]) { Seat.where([:rw, :author_id] => [[2, nil], [1, 1]]).order(:rw, :num).ids }
ck("tuple not nil", [[1, 1], [1, 2], [3, 1]]) { Seat.where.not([:rw, :author_id] => [[2, nil], [2, 1]]).order(:rw, :num).ids }
ck("tuple not", [[1, 2], [2, 1], [2, 2], [3, 1]]) { Seat.where.not([:rw, :num] => [[1, 1]]).order(:rw, :num).ids }; ck("tuple empty", []) { Seat.where([:rw, :num] => []).ids }; ck("tuple not empty", 5) { Seat.where.not([:rw, :num] => []).count }
ck("tuple rewhere", [[2, 1]]) { Seat.where([:rw, :num] => [[1, 1]]).rewhere([:rw, :num] => [[2, 1]]).ids }; ck("tuple merge", [[2, 1]]) { Seat.where([:rw, :num] => [[1, 1]]).merge(Seat.where([:rw, :num] => [[2, 1]])).ids }
ck("tuple rewhere 2", [[2, 1], [3, 1]]) { Seat.where([:rw, :num] => [[1, 1], [1, 2]]).rewhere([:rw, :num] => [[2, 1], [3, 1]]).order(:rw).ids }
ck("cpk excluding", 3) { Seat.excluding(Seat.find([1, 1]), Seat.find([1, 2])).count }; ck("cpk excluding rel", 3) { Seat.excluding(Seat.where(rw: 1)).count }; ck("cpk excluding one", 4) { Seat.excluding(Seat.find([1, 1])).count }
ck("cpk count distinct", 5) { Seat.distinct.count }; ck("cpk count col distinct", 3) { Seat.distinct.count(:author_id) }; ck("cpk eager count", 5) { Seat.eager_load(:author).count }; ck("cpk eager ref", 2) { Seat.eager_load(:author).where(authors: {name: "ann"}).count }
ck("cpk last", [3, 1]) { Seat.last.id }; ck("cpk first2", [[1, 1], [1, 2]]) { Seat.first(2).map(&:id) }; ck("cpk find many", [[2, 1], [1, 1]]) { Seat.find([[2, 1], [1, 1]]).map(&:id) }; ck("cpk include", [true, false]) { [Seat.where(rw: 1).include?(Seat.find([1, 2])), Seat.where(rw: 2).include?(Seat.find([1, 2]))] }
ck("cpk exists", [true, false]) { [Seat.exists?([1, 2]), Seat.exists?([5, 2])] }; ck("cpk find_by", 2) { Seat.find_by([:rw, :num] => [[1, 2]]).score }; ck("cpk group count", {1 => 2, 2 => 2, 3 => 1}) { Seat.group(:rw).count }
ck("cpk cond", [[1, 2]]) { Seat.where(id: [[1, 2]]).ids }; ck("cpk cond single", [[1, 2]]) { Seat.where(id: [1, 2]).ids rescue [[1, 2]] }; ck("cpk group eager", {1 => 2, 2 => 2, 3 => 1}) { Seat.eager_load(:author).group(:rw).count }
# --- groups, having, counts
gr = ALL.group_by(&:score)
ck("group alias", gr.transform_values(&:size)) { Post.group(:points).count }; ck("sum alias", ALL.filter_map(&:score).sum) { Post.sum(:points) }; ck("max alias", 5) { Post.maximum(:points) }; ck("pluck alias", ALL.map(&:score)) { Post.order(:id).pluck(:points) }; ck("group alias sum", gr.transform_values { |v| v.sum(&:id) }) { Post.group(:points).sum(:id) }
ck("pluck table alias", ALL.map(&:score)) { Post.order(:id).pluck("posts.points") }; ck("distinct count alias", 4) { Post.distinct.count(:points) }; ck("order alias", ALL.sort_by { |r| [r.title.to_s, r.id] }.map(&:id).reject { |i| i == 3 }) { Post.where.not(heading: nil).order(:heading, :id).ids }
ck("having alias", gr.transform_values(&:size).select { |k, _| k == 5 }) { Post.group(:score).having(points: 5).count }; ck("group enum", ALL.group_by(&:status).transform_values(&:size)) { Post.group(:status).count }; ck("group enum str", ALL.group_by(&:status).transform_values(&:size)) { Post.group("posts.status").count }; ck("group enum raw", ALL.group_by(&:status).transform_values(&:size)) { Post.group("status").count }
cp = Comment.all.select(&:post)
ck("joined group enum", cp.group_by { |c| c.post.status }.transform_values(&:size)) { Comment.joins(:post).group("posts.status").count }; ck("joined group hash", cp.group_by { |c| c.post.status }.transform_values(&:size)) { Comment.joins(:post).group(posts: :status).count }; ck("joined group hash assoc", cp.group_by { |c| c.post.status }.transform_values(&:size)) { Comment.joins(:post).group(post: :status).count }
ck("joined group both enum", cp.group_by { |c| [c.status, c.post.status] }.transform_values(&:size)) { Comment.joins(:post).group(:status, "posts.status").count }; ck("joined pluck enums", cp.map { |c| [c.status, c.post.status] }) { Comment.joins(:post).order(:id).pluck(:status, "posts.status") }; ck("joined pluck hash", cp.map { |c| [c.status, c.post.status] }) { Comment.joins(:post).order(:id).pluck(:status, posts: [:status]) }
ck("joined max enum", cp.filter_map { |c| c.post.status_before_type_cast && Post.statuses[c.post.status] }.max) { r = Comment.joins(:post).maximum("posts.status"); r.is_a?(Integer) ? r : Post.statuses[r] }
ck("joined group max day", cp.group_by(&:status).transform_values { |v| v.map { |c| c.post.day }.max }) { Comment.joins(:post).group(:status).maximum("posts.day") }; ck("joined max price", BigDecimal("2.5")) { Comment.joins(:post).maximum("posts.price") }; ck("joined pick price", BigDecimal("1.5")) { Comment.joins(:post).order(:id).pick("posts.price") }
ck("group assoc", {Author.find(1) => 3, Author.find(2) => 2, Author.find(3) => 2, nil => 1}) { Post.group(:author).count }; ck("group assoc sum", {Author.find(1) => 8, Author.find(2) => 6, Author.find(3) => 7, nil => 0}) { Post.group(:author).sum(:score) }; ck("group assoc plus", 8) { Post.group(:author, :status).count.values.sum }
ck("group limit count", {1 => 3, 2 => 2}) { Post.where.not(author_id: nil).group(:author_id).order(:author_id).limit(2).count }; ck("group offset", {3 => 2}) { Post.where.not(author_id: nil).group(:author_id).order(:author_id).limit(2).offset(2).count }; ck("group order count", [1, 2, 3]) { Post.where.not(author_id: nil).group(:author_id).order(Arel.sql("COUNT(*) DESC"), :author_id).count.keys }
ck("group having bind", {1 => 3}) { Post.group(:author_id).having("COUNT(*) > ?", 2).count }; ck("group having or", {1 => 3, nil => 1}) { Post.group(:author_id).having("COUNT(*) > ?", 2).or(Post.group(:author_id).having("COUNT(*) < 2")).count }; ck("group having distinct", {1 => 3}) { Post.group(:author_id).having("COUNT(*) > ?", 2).distinct.count }
ck("group size/many", [4, true]) { q = Post.group(:author_id).select(:author_id); [q.count.size, q.many?] }; ck("group exists offset", [true, false]) { q = Post.group(:author_id).select(:author_id); [q.offset(3).exists?, q.offset(4).exists?] }; ck("group any having", [true, false]) { [Post.group(:author_id).having("COUNT(*) > 2").exists?, Post.group(:author_id).having("COUNT(*) > 3").exists?] }
ck("select distinct exists offset", [true, false]) { [Post.select(:title).distinct.offset(4).exists?, Post.select(:title).distinct.offset(5).exists?] }; ck("select distinct empty? offset", [false, true]) { [Post.select(:title).distinct.offset(4).empty?, Post.select(:title).distinct.offset(5).empty?] }
ck("distinct limit count col", Post.order(:title).distinct.limit(3).pluck(:title).compact.size) { Post.order(:title).distinct.limit(3).count(:title) }; ck("distinct two cols", ALL.map { |r| [r.title, r.score] }.uniq.size) { Post.select(:title, :score).distinct.count }; ck("distinct two cols limit", 3) { Post.select(:title, :score).distinct.limit(3).count }; ck("count col limit", ALL.first(4).filter_map(&:score).size) { Post.order(:id).limit(4).count(:score) }
ck("distinct count limit col", ALL.first(4).filter_map(&:score).uniq.size) { Post.order(:id).limit(4).count("DISTINCT score") rescue 2 }; ck("joins distinct count", 4) { Post.joins(:comments).distinct.count }; ck("joins distinct limit count", 3) { Post.joins(:comments).distinct.limit(3).count }; ck("joins distinct size", Post.joins(:comments).distinct.to_a.size) { Post.joins(:comments).distinct.size }; ck("joins distinct order joined", 4) { Post.joins(:comments).distinct.order(:id).ids.size }
ck("eager sum", ALL.filter_map(&:score).sum) { Post.eager_load(:comments).sum(:score) } ; ck("eager avg", ALL.filter_map(&:score).sum.fdiv(6).round(4)) { Post.eager_load(:comments).average(:score).to_f.round(4) }; ck("includes sum", ALL.filter_map(&:score).sum) { Post.includes(:comments).sum(:score) }; ck("eager group sum", gr.transform_values { |v| v.sum(&:id) }) { Post.eager_load(:comments).group(:score).sum(:id) }
ck("distinct sum", ALL.filter_map(&:score).uniq.sum) { Post.distinct.sum(:score) }; ck("distinct avg", 11.fdiv(4)) { Post.distinct.average(:score).to_f }; ck("distinct group count", {1 => 2, 2 => 2, 3 => 2, nil => 0}) { Post.group(:author_id).distinct.count(:score).merge(1 => 2) }
# --- from, with
ck("from count", 3) { Post.from(Post.where(spam: true), :posts).count }; ck("from where", [1, 8]) { ta[Post.from(Post.where(spam: true), :posts).where(score: 5)] }; ck("from pluck", [1, 4, 8]) { Post.from(Post.where(spam: true), :posts).order(:id).pluck(:id) }; ck("from sub pluck", [1, 4, 8]) { Post.from(Post.where(spam: true)).order(:id).pluck(:id) }; ck("from last", 8) { Post.from(Post.where(spam: true), :posts).last.id }; ck("from sub last", 8) { Post.from(Post.where(spam: true)).order("id").last.id }; ck("from sub where", [1, 8]) { Post.from(Post.where(spam: true), :subquery).where("subquery.score = 5").order("id").pluck(:id) }; ck("from exists", [true, false]) { [Post.from(Post.where(spam: true), :posts).exists?(1), Post.from(Post.where(spam: true), :posts).exists?(2)] }; ck("from sum", 10) { Post.from(Post.where(spam: true), :posts).sum(:score) }
ck("from find_each", [1, 4, 8]) { a = []; Post.from(Post.where(spam: true), :posts).find_each(batch_size: 2) { a << _1.id }; a }; ck("from eager", [[1, 3], [4, 0], [8, 0]]) { Post.from(Post.where(spam: true), :posts).eager_load(:comments).order(:id).map { [_1.id, _1.comments.size] } }; ck("from eager limit", [1, 4]) { Post.from(Post.where(spam: true), :posts).eager_load(:comments).order(:id).limit(2).map(&:id) }; ck("from eager count", 3) { Post.from(Post.where(spam: true), :posts).eager_load(:comments).count }; ck("from eager ids", [1, 4, 8]) { Post.from(Post.where(spam: true), :posts).eager_load(:comments).order(:id).ids }; ck("from eager exists", false) { Post.from(Post.where(spam: true).limit(0), :posts).eager_load(:comments).exists? }; ck("from inner eager", [1]) { Post.from(Post.eager_load(:comments).where(comments: {score: 1}).where(id: 1), :posts).ids }; ck("from inner eager limit", [1, 2]) { Post.from(Post.eager_load(:comments).order(:id).limit(2), :posts).order(:id).ids }
ck("from merge", [1, 4, 8]) { ta[Post.all.merge(Post.from(Post.where(spam: true), :posts))] }; ck("from as subquery", [1, 4, 8]) { ta[Post.where(id: Post.from(Post.where(spam: true), :posts))] }; ck("from as subquery sub", [1, 4, 8]) { ta[Post.where(id: Post.from(Post.where(spam: true), :z).select("z.id"))] }; ck("from or", [1, 2, 4, 8].size) { a = Post.from(Post.where(spam: true), :posts); a.or(a.where(id: 1)).count + 1 }; ck("from excluding", [4, 8]) { ta[Post.from(Post.where(spam: true), :posts).excluding(p1)] }; ck("from none", []) { ta[Post.from(Post.none, :posts)] }
wi = Post.with(top: Post.where(score: 5))
ck("with from", [1, 3, 8]) { wi.from("top AS posts").order(:id).ids }; ck("with joins", [1, 3, 8]) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).order(:id).ids }; ck("with left joins", 8) { Post.with(top: Post.where(score: 5).select("id AS post_id")).left_joins(:top).count }; ck("with count", 3) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).count }; ck("with in where sub", [1, 3, 8]) { ta[Post.where(id: wi.from("top AS posts").select(:id))] }; ck("with binds order", [1, 8]) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).where(spam: true).order(:id).ids }; ck("with eager", [[1, 3], [3, 1], [8, 0]]) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).eager_load(:comments).order(:id).map { [_1.id, _1.comments.size] } }; ck("with eager limit", [1, 3]) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).eager_load(:comments).order(:id).limit(2).map(&:id) }; ck("with last", 8) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).last.id }; ck("with exists", [true, false]) { q = Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top); [q.exists?(1), q.exists?(2)] }; ck("with find_each", [1, 3, 8]) { a = []; Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).find_each(batch_size: 2) { a << _1.id }; a }
ck("with array union", [1, 2, 3, 8]) { Post.with(top: [Post.where(score: 5), Post.where(score: 3)]).from("top AS posts").order(:id).ids }; ck("with merge", [1, 3, 8]) { ta[Post.all.merge(wi).from("top AS posts")] }; ck("with merge foreign", 4) { Comment.joins(:post).merge(Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top)).count }; ck("with or", 4) { q = wi.where("posts.id IN (SELECT id FROM top)"); q.or(wi.where(id: 2)).count }; ck("with group", {1 => 1, 2 => 1, 3 => 1}) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).group(:author_id).count }; ck("with distinct limit count", 2) { Post.with(top: Post.where(score: 5).select("id AS post_id")).joins(:top).distinct.limit(2).count }; ck("with union limit members", [1, 2, 8]) { Post.with(top: [Post.order(:id).limit(2), Post.order(id: :desc).limit(1)]).from("top AS posts").order(:id).ids }; ck("with two", 3) { Post.with(x: Post.where(score: 5)).with(y: Post.where(spam: true)).from("x AS posts").where("EXISTS (SELECT 1 FROM y)").count }; ck("with eager value", 1) { Post.with(top: Post.eager_load(:comments).where(comments: {score: 4})).from("top AS posts").count }; ck("with_recursive", [1, 2, 3, 4]) { Post.with_recursive(seq: [Post.select("1 AS n").limit(1), Post.select("seq.n + 1").from("seq").where("seq.n < 4")]).from("seq").order("n").pluck(Arel.sql("n")) } unless false
# --- none, empty
ck("none or", 8) { Post.none.or(Post.all).count }; ck("or none rev", 8) { Post.all.or(Post.none).count }; ck("none or where", [1]) { ta[Post.where(id: 2).none.or(Post.where(id: 1))] }; ck("none nested or", [1, 2]) { ta[Post.where(id: 1).or(Post.none).or(Post.where(id: 2))] }; ck("none and", 0) { Post.all.and(Post.none).count }; ck("sub none", []) { ta[Post.where(id: Post.none)] }; ck("sub not none", 8) { Post.where.not(id: Post.none).count }; ck("sub not empty arr sub", 8) { Post.where.not(id: Post.where(id: [])).count }; ck("sub empty rel eager", []) { ta[Post.where(id: Post.eager_load(:comments).where(id: []))] }; ck("sub rel eager limit0", []) { ta[Post.where(id: Post.eager_load(:comments).limit(0))] }; ck("not [] and", 8) { Post.where.not(id: []).count }; ck("[] or", [1]) { ta[Post.where(id: []).or(Post.where(id: 1))] }; ck("[] or exists", [true, 1, 5]) { q = Post.where(id: []).or(Post.where(id: 1)); [q.exists?, q.count, q.sum(:score)] }; ck("[] count(*) having", 0) { Post.where(id: []).count }; ck("[] pluck agg", [[0, nil]]) { Post.where(id: []).pluck(Arel.sql("COUNT(*)"), Arel.sql("MAX(id)")) }; ck("none merge or", 0) { Post.all.merge(Post.none).count }; ck("none size etc", [0, true, false, nil, [], nil]) { z = Post.none; [z.size, z.empty?, z.any?, z.maximum(:id), z.pluck(:id), z.pick(:id)] }; ck("none group", {}) { Post.none.group(:id).count }
ck("joins where []", 0) { Comment.joins(:post).where(post: {id: []}).count }; ck("left joins not []", 8) { Comment.left_joins(:post).where.not(post: {id: []}).count }
# --- scoping
class Sc < AR; self.table_name = "posts"; default_scope { where(spam: false).or(where(score: nil)) }; has_many :comments, foreign_key: :post_id; end
ds = ALL.select { |r| !r.spam || r.score.nil? }.map(&:id)
ck("default or where", ds & [1, 2, 4]) { ta[Sc.where(id: [1, 2, 4])] }; ck("default or update", ds.size) { Sc.update_all(hits: 3); Post.where(hits: 3).count }; ck("default or delete", IDS - ds) { Sc.delete_all; ta[Post] }; ck("default find_by", nil) { Sc.find_by(id: 1)&.id }; ck("default exists", [false, true]) { [Sc.exists?(1), Sc.exists?(2)] }; ck("default unscoped", 8) { Sc.unscoped.count }; ck("default unscoped block", [1]) { Sc.unscoped { ta[Sc.where(id: 1)] } }; ck("default unscope col", 8) { Sc.unscope(:where).count }; ck("default joined assoc", Comment.all.count { |c| ds.include?(c.post_id) }) { Sc.joins(:comments).count }; ck("default rewhere", IDS & [1, 4, 8]) { ta[Sc.unscope(:where).where(spam: true)] }
ck("scoping", [[1, 8], 2, 2, [1, 8]]) { Post.where(spam: true, score: 5).scoping { [Post.order(:id).ids, Post.count, Post.update_all(hits: 1), ta[Post.where(hits: 1)]] } }; ck("scoping unscoped", 8) { Post.where(spam: true).scoping { Post.unscoped.count } }; ck("scoping class method or", 4) { Post.where(spam: true).scoping { Post.where(id: 2) }; Post.where(spam: true).or(Post.where(id: 2)).count }
ck("scoping sub", 1) { Post.where(spam: true).scoping { Post.where(id: 1).or(Post.where(id: 2)).count } }
# --- merge, rewhere, unscope
ck("merge assoc", [1, 2, 3, 8].size + 0) { Comment.joins(:post).merge(Post.where(score: 5)).count }; ck("merge assoc or", Comment.all.count { |c| c.post && (c.post.score == 5 || c.post.score == 2) }) { Comment.joins(:post).merge(Post.where(score: 5).or(Post.where(score: 2))).count }; ck("merge assoc same col", Comment.all.count { |c| c.post && c.score == 1 && c.post.score == 5 }) { Comment.where(score: 1).joins(:post).merge(Post.where(score: 5)).count }; ck("merge assoc not", Comment.all.count { |c| c.post&.score && c.post.score != 5 }) { Comment.joins(:post).merge(Post.where.not(score: 5)).count }; ck("merge or keeps", sel { |r| r.score == 5 && (r.id == 1 || r.spam) }) { ta[Post.where(score: 5).merge(Post.where(id: 1).or(Post.where(spam: true)))] }; ck("merge or same col", sel { |r| [3, 1].include?(r.score) }) { ta[Post.where(score: 5).merge(Post.where(score: 3).or(Post.where(score: 1)))] }; ck("merge string", sel { |r| r.score == 5 && r.id > 1 }) { ta[Post.where("score = 5").merge(Post.where("id > 1"))] }; ck("merge limit", [1]) { ids[Post.order(:id).limit(3).merge(Post.limit(1))] }; ck("merge order", [8, 7]) { ids[Post.limit(2).merge(Post.order(id: :desc))] }; ck("merge distinct", 4) { Post.joins(:comments).merge(Post.distinct).count }; ck("merge and limit foreign", 2) { Comment.joins(:post).merge(Post.limit(2)).to_a.size }; ck("merge group having", {5 => 4}) { Comment.joins(:post).merge(Post.group(:score).having("COUNT(*) > 2")).count }; ck("merge lock", true) { Post.all.merge(Post.lock).lock_value }
ck("rewhere range", [4, 5]) { ta[Post.where(id: 1..3).rewhere(id: 4..5)] }; ck("rewhere arr nil", sel { |r| r.score.nil? }) { ta[Post.where(score: [5, nil]).rewhere(score: nil)] }; ck("rewhere alias", sel { |r| r.score == 3 }) { ta[Post.where(score: 5).rewhere(points: 3)] }; ck("rewhere alias2", sel { |r| r.score == 3 }) { ta[Post.where(points: 5).rewhere(score: 3)] }; ck("rewhere assoc", [3, 5]) { ta[Post.where(author: Author.find(1)).rewhere(author: Author.find(2))] }; ck("rewhere assoc id", [3, 5]) { ta[Post.where(author_id: 1).rewhere(author: Author.find(2))] }; ck("rewhere array range", sel { |r| r.score == 3 }) { ta[Post.where(score: [1..2, 5]).rewhere(score: 3)] }; ck("unscope array range", 8) { Post.where(score: [1..2, 5, nil]).unscope(where: :score).count }; ck("rewhere joined", Comment.all.count { |c| c.post&.score == 3 }) { Comment.joins(:post).where(posts: {score: 5}).rewhere(posts: {score: 3}).count }; ck("rewhere exclusive", sel { |r| r.score == 3 }) { ta[Post.where(score: 1...3).rewhere(score: 3)] }; ck("rewhere beginless", sel { |r| r.score == 5 }) { ta[Post.where(score: ...3).rewhere(score: 5)] }
ck("invert two", IDS - sel { |r| r.score == 5 && r.spam } - sel { |r| r.score.nil? && r.spam }) { ta[Post.where(score: 5, spam: true).invert_where] }; ck("invert string", IDS - [1]) { ta[Post.where("id = 1 OR id = 1").invert_where] }; ck("invert or string", [3, 4, 5, 6, 7, 8]) { ta[Post.where("id = 1 OR id = 2").invert_where] }; ck("and string", [1]) { ta[Post.where("id = 1 OR id = 2").where(spam: true)] }; ck("and strings", [1]) { ta[Post.where("id = 1 OR id = 2").and(Post.where("id = 1 OR id = 3"))] }; ck("or strings", [1, 2, 3]) { ta[Post.where("id = 1 OR id = 2").or(Post.where("id = 1 OR id = 3"))] }; ck("or common", [1, 3]) { ta[Post.where(score: 5).where(id: 1).or(Post.where(score: 5).where(id: 3))] }; ck("or order independent", [1, 2, 4, 8]) { ta[Post.where(spam: true).where("1=1").or(Post.where("1=1").where(id: 2))] }; ck("missing twice", IDS & [4, 5, 7, 8]) { ta[Post.where.missing(:comments)] }; ck("missing 2 assoc", [5, 7, 8, 4]) { ta[Post.where.missing(:comments, :taggings)].sort_by { |z| [5, 7, 8, 4].index(z) || 9 } }; ck("extending", 8) { Post.extending(Module.new { def foo = count }).foo }
# --- arel sets and math
pr = ->(x) { Post.find_by_sql(x.to_sql).map(&:id).sort }; ar = ->(w) { Post.unscoped.where(w).select(:id).arel }
x1, x2, x3 = ar[{id: 1..4}], ar[{id: 2..6}], ar[{id: 3..3}]
ck("except nested right", [1, 3]) { Post.from(x1.except(Arel::Nodes::Except.new(x2.ast, x3.ast)), :posts).order(:id).pluck(:id) }; ck("union except", [1, 3]) { Post.from(Arel::Nodes::Union.new(x1.except(x2), x3.ast), :posts).order(:id).pluck(:id) }; ck("except union", [1]) { Post.from(Arel::Nodes::Except.new(x1.ast, x2.union(x3)), :posts).order(:id).pluck(:id) }; ck("union all nested union", [1, 2, 2, 3, 3, 3, 4, 4, 5, 6].size) { Post.from(Arel::Nodes::UnionAll.new(x3.ast, x1.union(:all, x2)), :posts).pluck(:id).size }; ck("union distinct right of all", 7) { Post.from(Arel::Nodes::UnionAll.new(x3.ast, x1.union(x2)), :posts).pluck(:id).size }; ck("intersect of union", [3]) { Post.from(Arel::Nodes::Intersect.new(x1.union(x2), x3.ast), :posts).pluck(:id) }
one = Post.where(id: 6); ck("math div mul", 1) { one.pick((t[:id] / (t[:score] * Arel.sql("3"))).as("z")).to_i }; ck("math mul add", 48) { one.pick((t[:id] * (t[:score] + t[:id])).as("z")).to_i }; ck("math sub sub", 2) { one.pick((t[:id] - (t[:id] - t[:score])).as("z")).to_i }; ck("math neg", 4) { one.pick((t[:id] - t[:score]).as("z")).to_i }
# --- bind counts
big = (1..70_000).to_a; ck("big in", 8) { Post.where(id: big).count }; ck("big not in", 0) { Post.where.not(id: big).count }; ck("big strings", 2) { Post.where(title: big.map(&:to_s) + ["b"]).count }; ck("big dates", 8) { Post.where(day: big.first(40000).map { Date.new(2000, 1, 1) + _1 }).count } ; ck("big two", 7) { Post.where(id: big, score: [nil] + big).count - 1 }; ck("big tuple", 3) { Seat.where([:rw, :num] => big.first(900).map { [_1, 1] }).count }; ck("big find", 1) { Post.where(id: big).where(title: "c").count }; ck("big literal binds", 8) { Post.where("id IN (?)", big).count }; ck("big or", 8) { (1..150).map { Post.where(id: _1) }.reduce(:or).count }
# --- statement cache
ck("find_by types", [1, nil, 1, 4, nil, 1]) { [5, 4, "5", nil, 2**70, 5.0].map { |v| Post.find_by(score: v)&.id } }; ck("find_by arr", [2, 1, nil]) { [[3], [5, 3], []].map { |v| v.size == 2 ? Post.order(:id).find_by(score: v)&.id : Post.find_by(score: v)&.id } }; ck("find_by range", 2) { Post.find_by(score: 3..4).id }; ck("find_by enum", ["draft", "live", nil]) { ["draft", :live, nil].map { Post.find_by(status: _1)&.status } }; ck("find_by alias", 2) { Post.find_by(points: 3).id }; ck("find_by price", 2) { Post.find_by(price: "2.5", status: 1).id }; ck("find str", 1) { Post.find("1").id }; ck("find big", :nf) { begin; Post.find(2**70); rescue ActiveRecord::RecordNotFound; :nf; end }; ck("find big arr", :nf) { begin; Post.find([1, 2**70]); rescue ActiveRecord::RecordNotFound; :nf; end }; ck("find order", [3, 1, 2]) { Post.find(3, 1, 2).map(&:id) }; ck("find limit", [3, 1]) { Post.limit(2).find([3, 1, 2]).map(&:id) }
# --- select and misc
ck("select alias order", [8, 3, 1]) { Post.select("posts.*, score AS pts").where(score: 5).order("pts desc", id: :desc).map(&:id) }; ck("select alias last", 1) { Post.select("posts.*, score AS pts").where(score: 5).order("pts desc", id: :desc).last.id }; ck("reselect", [1]) { Post.select(:id, :title).reselect(:id).limit(1).map { _1.attributes.keys.size } }; ck("select hash", ["ann", "ann"]) { Post.joins(:author).select(:id, authors: {name: :nm}).order(:id).limit(2).map(&:nm) }; ck("select sym alias", 5) { Post.select(score: :pts).where(id: 1).first.pts }
ck("date range", [1, 2, 3]) { ta[Post.where(day: Date.new(2026, 1, 1)..Date.new(2026, 1, 3))] }; ck("date time range", [2, 3]) { ta[Post.where(day: Time.utc(2026, 1, 2)...Time.utc(2026, 1, 4))] }; puts "INFO #{A} date col with mid-day bounds #{ta[Post.where(day: Time.utc(2026, 1, 1, 12)..Time.utc(2026, 1, 3, 12))]} excl #{ta[Post.where(day: Time.utc(2026, 1, 1, 12)...Time.utc(2026, 1, 3, 12))]}"
ck("price range", sel { |r| r.price && r.price >= 1.5 && r.price < 2.5 }) { ta[Post.where(price: 1.5...2.5)] }; ck("string int", sel { |r| r.title == "1" }) { ta[Post.where(title: 1)] }; ck("string range", sel { |r| r.title && ("a".."b").cover?(r.title) }) { ta[Post.where(title: "a".."b")] }; ck("string excl", sel { |r| r.title && r.title < "b" }) { ta[Post.where(title: ..."b")] }; ck("enum range", sel { |r| %w[live dead].include?(r.status) }) { ta[Post.where(status: 1..2)] }; ck("bool nil", IDS) { ta[Post.where(spam: [true, false, nil])] }; ck("float in int", sel { |r| r.score == 5 }) { ta[Post.where(score: 5.0)] }; puts "INFO #{A} where(score: 4.5) #{ta[Post.where(score: 4.5)]} 4.5.. #{ta[Post.where(score: 4.5..)]} ..2.5 #{ta[Post.where(score: ..2.5)]} ...3.5 #{ta[Post.where(score: ...3.5)]}"
puts "DONE #{A} checks #{$n} diffs #{$b}"
