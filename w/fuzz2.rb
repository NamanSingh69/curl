# frozen_string_literal: true
# Random relations: every way to ask must agree with the loaded records.
require_relative "common"
SEED = (ENV["SEED"] || rand(10**6)).to_i; R = Random.new(SEED); T0 = Time.now; LIMIT = (ENV["SECS"] || 200).to_i
class Array; def rnd = self[R.rand(size)]; end
def chance(x) = R.rand < x
def fill
  [Author, Post, Comment, Tag, Link].each(&:delete_all)
  Author.insert_all((1..4).map { |i| {id: i, name: [nil, "a", "b"].rnd, grade: [nil, 1, 2].rnd, status: [0, 1, 2].rnd} })
  Post.insert_all((1..9).map { |i| {id: i, author_id: [nil, 1, 2, 3, 4, 5].rnd, editor_id: [nil, 1, 2, 3].rnd, score: [nil, 1, 2, 3].rnd, title: [nil, "a", "b", "a,b"].rnd, status: [nil, 0, 1, 2].rnd, spam: chance(0.5)} })
  Comment.insert_all((1..10).map { |i| {id: i, post_id: 1 + R.rand(9), score: [nil, 1, 2, 3].rnd, status: [0, 1, 2].rnd} })
  Tag.insert_all((1..3).map { |i| {id: i, name: "t#{i}", score: [nil, 1, 2].rnd} })
  Link.insert_all((1..9).map { |i| {id: i, post_id: 1 + R.rand(9), tag_id: 1 + R.rand(3)} })
end
SEEN = Hash.new(0); ERR = Hash.new(0)
def bad(kind, text, want, got)
  k = kind + (got.is_a?(Exception) ? " " + got.class.name + " " + got.message.lines.first.to_s.gsub(/\d+/, "N")[0, 90] : ""); SEEN[k] += 1
  return if SEEN[k] > 2
  puts "RESULT BAD #{A} #{kind} | #{text}\n   want #{want.inspect[0, 200]}\n   got  #{(got.is_a?(Exception) ? got.class.name + ": " + got.message.lines.first.to_s.strip : got.inspect)[0, 300]}\n   sql  #{SQL.last(2).join(" ;; ")[0, 900]}"
end
def chk(kind, text, want, sp: false)
  SQL.clear
  got = nil
  if sp then ActiveRecord::Base.transaction(requires_new: true) { got = begin; yield; rescue StandardError => e; e; end; raise ActiveRecord::Rollback }
  else got = begin; yield; rescue StandardError => e; e; end end
  bad(kind, text, want, got) if got != want
end
T = Post.arel_table
# returns [relation, text, facts]
def rel
  f = {many: false, eager: false, lim: false, sel: false, from: false, don: false, dist: false, ordj: false, wj: false}
  q, t = case R.rand(10)
         when 0, 1 then f[:from] = true; i = [Post.where(spam: true), Post.order(:id).limit(6), Post.where(score: [1, nil]).order(id: :desc)].rnd; [Post.from(i, :posts), "Post.from(#{i.to_sql})"]
         when 2 then f[:with] = true; [Post.with(top: Post.where(score: 1..2).select("id AS post_id")).joins(:top), "with(top 1..2).joins(:top)"]
         when 3 then f[:don] = true; c = %i[author_id score].rnd; d = %i[asc desc].rnd; [Post.order(c).order(title: d, id: :asc).distinct_on(c), "order(#{c}, title #{d}, id).distinct_on(#{c})"]
         when 4 then [Author.find(R.rand(1..4)).posts, "author.posts"]
         else [Post.all, "Post"] end
  app = ->(s, &b) { q = b.(q); t += ".#{s}" }
  ops = R.rand(1..5)
  ops.times do
    case R.rand(13)
    when 0, 1 then v = [nil, 1, [1, nil], [2, 3], (..2), (2..), []].rnd; c = :score; chance(0.3) ? app.("where.not(score: #{v.inspect})") { _1.where.not(c => v) } : app.("where(score: #{v.inspect})") { _1.where(c => v) }
    when 2 then v = [%w[live draft], "dead", [nil, "live"], nil].rnd; app.("where(status: #{v.inspect})") { _1.where(status: v) }
    when 3 then (f[:many] = true; app.("joins(:comments)") { _1.joins(:comments) }) unless f[:don]
    when 4 then app.("joins(:author)") { _1.joins(:author) }
    when 5 then (f[:many] = true; app.("left_joins(:comments)") { _1.left_joins(:comments) }) unless f[:don]
    when 6, 7 then a = [:comments, :author, :tags, :editor, [:comments, :author]].rnd; f[:eager] = true; app.("eager_load(#{a.inspect})") { _1.eager_load(a) }
    when 8 then (f[:eager] = true; f[:wj] = true; v = [1, [1, nil], 2..].rnd; app.("includes(:comments).where(comments: {score: #{v.inspect}})") { _1.includes(:comments).where(comments: {score: v}) }) unless f[:don]
    when 9 then f[:dist] = true; app.("distinct") { _1.distinct } unless f[:don]
    when 10 then app.("where(author: on/off)") { _1.joins(:author).where(author: {status: %w[on off]}) }
    when 11 then app.("merge(where title)") { _1.merge(Post.where(title: ["a", "a,b"])) }
    when 12 then app.("where(id: sub)") { _1.where(id: Post.where(spam: false)) }
    end
  end
  f[:dist] = q.distinct_value
  unless f[:don]
    o = R.rand(9); o = 0 if f[:dist] && o > 3
    case o
    when 0 then app.("order(id)") { _1.order(:id) }
    when 1 then app.("order(score desc, id)") { _1.order(score: :desc, id: :asc) }
    when 2 then app.("order('posts.title, posts.id DESC')") { _1.order("posts.title, posts.id DESC") }
    when 3 then app.("order(nulls)") { _1.order(T[:score].asc.nulls_last, T[:id].desc) }
    when 4 then app.("in_order_of") { _1.in_order_of(:status, ["live", nil, "draft"], filter: false).order(:id) }
    when 5 then app.("in_order_of filter") { _1.in_order_of(:score, [3, 1]).order(:id) }
    when 6 then app.("order(raw)") { _1.order(Arel.sql("posts.score IS NULL, posts.id DESC")) }
    when 7 then if q.joins_values.include?(:author) then f[:ordj] = true; app.("order(author name)") { _1.order(author: {name: :desc}).order(:id) } else app.("order(id desc)") { _1.order(id: :desc) } end
    when 8 then if q.joins_values.include?(:comments) || (f[:wj]) then f[:ordj] = true; f[:ordc] = true; app.("order(comments.score, id)") { _1.order("comments.score DESC, posts.id") } else app.("fallback_order") { _1.fallback_order(id: :desc) } end
    end
  end
  if chance(0.45) then l = R.rand(5); f[:lim] = true; app.("limit(#{l})") { _1.limit(l) } end
  if chance(0.25) then o = R.rand(4); f[:lim] = true; f[:off] = true; app.("offset(#{o})") { _1.offset(o) } end
  [q, t, f]
end
def known_pg(e) = e.message =~ /SELECT DISTINCT, ORDER BY|DISTINCT ON/ ; n = 0; fill
while Time.now - T0 < LIMIT
  n += 1; fill if n % 15 == 0
  q, t, f = begin; rel; rescue StandardError => e; bad("build", "n #{n}", nil, e); next; end
  recs = begin; q.spawn.to_a; rescue StandardError => e; ERR[e.message.lines.first.to_s.gsub(/\d+/, "N")[0, 110]] += 1; (puts "ERR #{A} #{t}\n    #{e.message.lines.first.to_s[0, 200]}\n    #{SQL.last.to_s[0, 500]}") if ERR[e.message.lines.first.to_s.gsub(/\d+/, "N")[0, 110]] == 1; next; end
  w = recs.map(&:id); g = f[:eager] ? "eager " : ""; g += "don " if f[:don]; g += "from " if f[:from]; g += "with " if f[:with]; g += "dist " if f[:dist]; g += "many " if f[:many]; g += "lim " if f[:lim]
  # the same without eager loading, when nothing refers to the joined table
  if f[:eager] && !f[:wj]
    p = q.except(:eager_load, :includes).preload(:author); p2 = begin; p.to_a.map(&:id); rescue StandardError; nil; end
    bad(g + "eager vs plain", t, f[:many] ? p2.uniq : p2, w) if p2 && !(f[:many] && f[:lim]) && (f[:many] ? p2.uniq.sort != w.sort : p2 != w)
  end
  multi = f[:eager] && f[:many] # records once, rows often: counts are of records
  chk(g + "count", t, w.size) { q.spawn.count }
  chk(g + "count all/size", t, [w.size] * 3) { [q.spawn.count(:all), q.spawn.size, q.spawn.load.size] }
  chk(g + "exists/empty", t, [w.any?, w.empty?, w.any?, w.empty?]) { [q.spawn.exists?, q.spawn.empty?, q.spawn.any?, q.spawn.none?] }
  chk(g + "many/one", t, [w.size > 1, w.size == 1]) { [q.spawn.many?, q.spawn.one?] }
  chk(g + "ids", t, w) { q.spawn.ids }
  chk(g + "pluck id", t, w) { f[:eager] ? q.spawn.pluck(:id).uniq : q.spawn.pluck(:id) }
  chk(g + "pluck score", t, recs.map { [_1.id, _1.score] }) { z = q.spawn.pluck(:id, :score); f[:eager] ? z.uniq : z }
  chk(g + "first/last", t, [w.first, w.last, w[1], w[-2], w.first(2), w.last(2)]) { [q.spawn.first&.id, q.spawn.last&.id, q.spawn.second&.id, q.spawn.second_to_last&.id, q.spawn.first(2).map(&:id), q.spawn.last(2).map(&:id)] } unless f[:many] && !f[:dist] && (!f[:eager] || true)
  chk(g + "take/pick", t, [w.any?, w.first]) { [!q.spawn.take.nil?, q.spawn.pick(:id)] }
  chk(g + "include?", t, (1..9).map { w.include?(_1) }) { Post.order(:id).map { |r| q.spawn.include?(r) } }
  chk(g + "reverse", t, w.reverse) { q.reverse_order.map(&:id) } unless f[:lim] || (f[:many] && !f[:dist])
  chk(g + "subquery", t, w.uniq.sort) { Post.where(id: q.spawn).order(:id).ids }
  chk(g + "not subquery", t, (1..9).to_a - w) { Post.where.not(id: q.spawn).order(:id).ids }
  chk(g + "from outer", t, w.tally) { Post.from(q.spawn, :posts).map(&:id).tally } unless f[:eager]
  chk(g + "with outer", t, w.tally) { Post.with(zz: q.spawn).from("zz AS posts").map(&:id).tally } unless f[:eager]
  unless f[:lim]
    ids = [2, 4, 5, 7];
    chk(g + "where after", t, w & ids) { q.where(id: ids).map(&:id).uniq } unless f[:don]
    chk(g + "find_by", t, (1..9).map { w.include?(_1) }) { (1..9).map { |i| !q.spawn.find_by(id: i).nil? } }
    chk(g + "exists?(id)", t, (1..9).map { w.include?(_1) }) { (1..9).map { |i| q.spawn.exists?(i) } }
    chk(g + "excluding", t, w - [3, 4]) { q.excluding(Post.find([3, 4])).map(&:id).uniq } unless f[:don] || (f[:many] && !f[:dist] && !f[:eager])
    vs = recs.filter_map(&:score)
    chk(g + "max/min", t, [vs.max, vs.min]) { [q.spawn.maximum(:score), q.spawn.minimum(:score)] }
    chk(g + "distinct count col", t, vs.uniq.size) { q.spawn.distinct.count(:score) } unless f[:don]
    chk(g + "count col", t, vs.size) { q.spawn.count(:score) } unless f[:dist] || f[:eager]
    chk(g + "sum", t, vs.sum) { q.spawn.sum(:score) } unless f[:dist] || f[:eager]
    chk(g + "group count", t, recs.map(&:status).tally) { q.reorder(nil).fallback_order(nil).group(:status).count } unless f[:don]
    chk(g + "group don count", t, recs.map(&:status).tally) { q.group(:status).count } if f[:don] && !f[:eager]
    chk(g + "or", t, (w | Post.where(id: 1).ids & w).uniq) { q.or(q.where(id: 1)).map(&:id).uniq } unless f[:don]
  end
  chk(g + "count col lim", t, recs.filter_map(&:score).size) { q.spawn.count(:score) } if f[:lim] && !f[:dist] && !f[:eager]
  unless f[:many] && !f[:eager] && !f[:dist]
    bs = R.rand(1..3)
    chk(g + "find_each", t, f[:lim] ? w.size : w.sort) { a = []; q.spawn.find_each(batch_size: bs) { a << _1.id }; f[:lim] ? a.size : a } unless f[:off]
    chk(g + "in_batches", t, f[:lim] ? w.size : w.sort) { a = []; q.spawn.in_batches(of: bs) { a.concat(_1.pluck(:id).uniq) }; f[:lim] ? a.size : a } unless f[:off]
  end
  next if f[:from] || f[:dist] || f[:don] || f[:with]
  chk(g + "update_all", t, w.uniq.sort, sp: true) { q.spawn.update_all(hits: 7); Post.where(hits: 7).order(:id).ids }
  chk(g + "update_all sql", t, w.uniq.sort, sp: true) { q.spawn.update_all("hits = 7"); Post.where(hits: 7).order(:id).ids }
  chk(g + "delete_all", t, (1..9).to_a - w, sp: true) { q.spawn.delete_all; Post.order(:id).ids }
end
puts "RESULT #{A} seed #{SEED}: #{n} relations\n KINDS\n#{SEEN.sort_by { -_2 }.map { |k, v| "   #{v} #{k}" }.join("\n")}\n ERRORS\n#{ERR.sort_by { -_2 }.map { |k, v| "   #{v} #{k}" }.join("\n")}"
