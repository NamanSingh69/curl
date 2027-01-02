# frozen_string_literal: true
# Random association options and random operations; the end state of the rows against a plain Ruby model.
require_relative "common"
ActiveRecord::Schema.define do
  create_table(:owners, force: true) { |t| t.string :name; t.string :code; t.integer :items_count, default: 0; t.timestamps null: true }
  create_table(:items, force: true) { |t| t.string :owner_type; t.string :owner_id; t.string :name; t.integer :links_count, default: 0; t.timestamps null: true }
  create_table(:links, force: true) { |t| t.integer :owner_id; t.integer :item_id; t.timestamps null: true }
end
$k = 0; $c = 0
def config
  i = ($k += 1); on = "Owner#{i}"; n = "Item#{i}"; ln = "Link#{i}"
  kind = %i[many many one through through].rnd
  c = { kind: kind, dependent: [nil, :destroy, :delete_all, :nullify].rnd, autosave: [nil, true, true].rnd, nested: yes(0.4), counter: yes(0.5), touch: yes(0.4), poly: yes(0.25), code: yes(0.25), inverse: %i[auto none].rnd, bt_autosave: [nil, nil, true].rnd, bt: yes(0.85), validate: [nil, nil, false].rnd }
  c[:dependent] = :delete if c[:dependent] == :delete_all && kind == :one
  c[:counter] = false if kind == :one || !c[:bt]; c[:poly] = false if kind == :through
  c[:code] = false if kind == :through
  o = Object.const_set(on, Class.new(ActiveRecord::Base) { self.table_name = "owners" }); t = Object.const_set(n, Class.new(ActiveRecord::Base) { self.table_name = "items" }); l = Object.const_set(ln, Class.new(ActiveRecord::Base) { self.table_name = "links" })
  c[:o] = o; c[:t] = t; c[:l] = l
  opt = { class_name: n }; opt[:dependent] = c[:dependent] if c[:dependent]; opt[:autosave] = true if c[:autosave]; opt[:validate] = false if c[:validate] == false
  if kind == :through
    jo = {}; jo[:dependent] = [nil, :destroy, :delete_all].rnd; c[:jdep] = jo[:dependent]; jo.compact!
    opt[:dependent] = nil if opt[:dependent] == :nullify; c[:dependent] = nil if c[:dependent] == :nullify; opt.compact!
    o.has_many :links, class_name: ln, foreign_key: :owner_id, inverse_of: (c[:inverse] == :auto ? :owner : nil), **jo
    l.belongs_to :owner, class_name: on, optional: true, touch: c[:touch], counter_cache: (c[:counter] ? :items_count : nil)
    l.belongs_to :item, class_name: n, optional: true, counter_cache: (c[:bt] ? :links_count : nil)
    t.has_many :links, class_name: ln, foreign_key: :item_id, inverse_of: :item, dependent: :delete_all
    o.has_many :items, through: :links, source: :item, **opt.except(:class_name)
  else
    opt[:primary_key] = :code if c[:code]
    opt[c[:poly] ? :as : :foreign_key] = c[:poly] ? :owner : :owner_id
    opt[:inverse_of] = c[:bt] && c[:inverse] == :auto ? :owner : nil; opt.delete(:inverse_of) if opt[:inverse_of].nil?
    if c[:bt]
      bo = { optional: true, touch: c[:touch] }; bo[:counter_cache] = :items_count if c[:counter]; bo[:autosave] = true if c[:bt_autosave]; bo[:primary_key] = :code if c[:code]
      c[:poly] ? bo[:polymorphic] = true : bo[:class_name] = on
      bo[:inverse_of] = kind == :many ? :items : :item if c[:inverse] == :auto && !c[:poly]
      t.belongs_to :owner, **bo
    end
    kind == :many ? o.has_many(:items, **opt) : o.has_one(:item, **opt)
  end
  a = kind == :one ? :item : :items; o.accepts_nested_attributes_for(a, allow_destroy: true) if c[:nested]; c[:a] = a
  c[:auto] = c[:autosave] || c[:nested]
  c[:text] = c.except(:o, :t, :l, :text, :a).map { "#{_1}: #{_2.inspect}" }.join(", ")
  c
end
def nm = "n#{$c += 1}"
CONF = Array.new(150) { config }
def mem(c, o) = c[:kind] == :one ? [o.item].compact : o.items.to_a
def round(c)
  log = [c[:text]]; $c = 0; o, t, l, a = c.values_at(:o, :t, :l, :a); thr = c[:kind] == :through; one = c[:kind] == :one
  [o, t, l].each { _1.unscoped.delete_all }
  os = [o.create!(name: "A", code: "ca"), o.create!(name: "B", code: "cb")]; ts = Array.new(5) { t.create!(name: nm) }
  # own: item => array of owners (through: may repeat)   name: item => last name that must be saved
  own = {}.compare_by_identity; name = {}.compare_by_identity; gone = Set.new.compare_by_identity; marked = Set.new.compare_by_identity; pend = Set.new.compare_by_identity
  ts.each { own[_1] = []; name[_1] = _1.name }
  id = ->(x) { ts.index(x) ? "t#{ts.index(x)}" : "?" }
  first = one ? [[0, 0], [1, 1]] : [[0, 0], [0, 1], [1, 2]]
  first.each { |x, y| if one then os[x].item = ts[y] else os[x].items << ts[y] end; own[ts[y]] << os[x]; log << "o#{x}.#{a} #{one ? "=" : "<<"} t#{y}" }
  if yes(0.6) then os = os.map { o.find(_1.id) }; own.each { |k, v| own[k] = v.map { |z| os.find { |u| u.id == z.id } } }; log << "o0, o1 fetched again"; if yes(0.5) then old = ts; ts = ts.map { t.find(_1.id) }; old.zip(ts) { |p, q| own[q] = own.delete(p).map { |z| os.find { |u| u.id == z.id } }; name[q] = name.delete(p) }; log << "t0..t4 fetched again"; end; end
  if yes(0.3) then os << o.new(name: "C", code: "cc"); log << "o2 = Owner.new"; end
  drop = lambda do |x, z, destroy|  # x leaves z
    own[x].reject! { _1.equal?(z) }
    gone << x if destroy && !thr
  end
  find = ->(z, x) { mem(c, z).find { |y| y.equal?(x) || (x.id && y.id == x.id) } }
  canon = ->(y) { ts.find { |x| x.equal?(y) || (x.id && x.id == y.id) } }
  (1 + R.rand(6)).times do
    zi = R.rand(os.size); z = os[zi]; free = ts.reject { |x| gone.include?(x) || marked.include?(x) || own[x].any? { |q| q.new_record? && !q.equal?(z) } || (x.new_record? && own[x].any?) }
    cur = ts.select { |x| own[x].any? { _1.equal?(z) } && !gone.include?(x) && !marked.include?(x) }
    op = one ? %i[assign assign nil build create_ attr nested load save mark detach].rnd : %i[add add build create_ assign ids delete destroy clear delete_all destroy_all attr nested nested_destroy load save mark move detach reset].rnd
    dep = c[:dependent]
    case op
    when :add then xs = free.sample(1 + R.rand(2), random: R).reject { |x| cur.include?(x) }; next if xs.empty?
      log << "o#{zi}.items << [#{xs.map(&id).join(", ")}]"; z.items << xs; xs.each { |x| thr ? own[x] << z : own[x] = [z]; pend << x if x.new_record? }
    when :assign
      if one
        x = free.reject { cur.include?(_1) }.rnd; next unless x; log << "o#{zi}.item = #{id.(x)}"; z.item = x
        cur.each { |y| drop.(y, z, %i[destroy delete].include?(dep)) }; own[x] = [z]
      else
        xs = free.sample(R.rand(4), random: R); next if z.new_record? && cur.any?
        log << "o#{zi}.items = [#{xs.map(&id).join(", ")}]"; z.items = xs; (cur - xs).each { |y| drop.(y, z, %i[destroy delete_all].include?(dep)) }; (xs - cur).each { |x| thr ? own[x] << z : own[x] = [z] }
      end
    when :ids then next if z.new_record? || cur.any?(&:new_record?); xs = free.reject(&:new_record?).sample(R.rand(4), random: R); log << "o#{zi}.item_ids = [#{xs.map(&id).join(", ")}]"; z.item_ids = xs.map(&:id)
      (cur - xs).each { |y| drop.(y, z, %i[destroy delete_all].include?(dep)) }; (xs - cur).each { |x| thr ? own[x] << z : own[x] = [z] }
      ts.each_with_index { |x, i| if (y = mem(c, z).find { |q| q.id == x.id }) && !y.equal?(x) && !x.changed? then own[y] = own.delete(x); name[y] = name.delete(x); ts[i] = y; end }
    when :nil then log << "o#{zi}.item = nil"; z.item = nil; cur.each { |y| drop.(y, z, %i[destroy delete].include?(dep)) }
    when :build, :create_ then next if op == :create_ && z.new_record?; next if one && cur.any?(&:new_record?)
      v = nm; x = one ? (op == :build ? z.build_item(name: v) : z.create_item!(name: v)) : (op == :build ? z.items.build(name: v) : z.items.create!(name: v))
      cur.each { |y| drop.(y, z, %i[destroy delete].include?(dep)) } if one
      ts << x; own[x] = [z]; name[x] = v; log << "#{id.(x)} = o#{zi}.#{op}(item, #{v})"
    when :delete, :destroy then x = cur.rnd; next unless x; log << "o#{zi}.items.#{op}(#{id.(x)})"; z.items.public_send(op, x); drop.(x, z, op == :destroy || %i[destroy delete_all].include?(dep))
      gone << x if x.new_record? && own[x].empty?
    when :clear, :delete_all, :destroy_all then next if z.new_record? || cur.any?(&:new_record?); log << "o#{zi}.items.#{op}"; z.items.public_send(op); cur.each { |y| drop.(y, z, op == :destroy_all || %i[destroy delete_all].include?(dep)) }
    when :attr then x = cur.rnd; next unless x && (c[:auto] || x.new_record?); y = find.(z, x); next unless y; v = nm; y.name = v; name[x] = v; log << "#{id.(x)} (from o#{zi}.#{a}).name = #{v}"; pend << x
    when :nested then next unless c[:nested] && !z.new_record?; x = cur.reject(&:new_record?).rnd; next if one && !x; v = nm
      if one then z.item_attributes = { id: x.id, name: v } else h = []; h << { id: x.id, name: v } if x; w = nm; h << { name: w }; before = z.association(:items).target.dup; z.items_attributes = h; y = (z.association(:items).target - before).find(&:new_record?); ts << y; own[y] = [z]; name[y] = w end
      name[x] = v if x; log << "o#{zi}.#{a}_attributes = [#{"{id: #{id.(x)}, name: #{v}}" if x}#{", {name: #{w}}" unless one}]"
    when :nested_destroy then next unless c[:nested] && !z.new_record?; x = cur.reject(&:new_record?).rnd; next unless x; log << "o#{zi}.items_attributes = [{id: #{id.(x)}, _destroy: 1}]"; z.items_attributes = [{ id: x.id, _destroy: "1" }]; marked << x
    when :mark then next unless c[:auto]; x = cur.reject(&:new_record?).rnd; next unless x; y = find.(z, x); next unless y; log << "#{id.(x)} (from o#{zi}.#{a}).mark_for_destruction"; y.mark_for_destruction; marked << x
    when :load then log << "o#{zi}.#{a}.load"; mem(c, z)
    when :reset then next if cur.any? { |x| x.new_record? || pend.include?(x) || x.changed? } || z.new_record? || marked.any? || z.association(:items).target.any?(&:changed_for_autosave?); log << "o#{zi}.items.reset"; z.items.reset
    when :save then log << "o#{zi}.save!"; z.save!; marked.to_a.each { |x| if own[x].any? { _1.equal?(z) } then drop.(x, z, true); marked.delete(x); end }
    when :move then x = free.reject(&:new_record?).rnd; next unless x && c[:bt] && !thr && !z.new_record?; log << "#{id.(x)}.update!(owner: o#{zi})"; x.update!(owner: z); own[x] = [z]
    when :detach then x = free.reject(&:new_record?).rnd; next unless x && c[:bt] && !thr; log << "#{id.(x)}.update!(owner: nil)"; x.update!(owner: nil); own[x] = []
    end
  end
  return if one && os.any? { |z| ts.count { |x| own[x].any? { _1.equal?(z) } && !gone.include?(x) } > 1 }
  order = os.shuffle(random: R); order.each { |z| log << "o#{os.index(z)}.save!  # final"; z.save! }
  marked.each { |x| own[x].dup.each { |z| drop.(x, z, true) } }
  tag = "#{c[:kind]}"
  ts.each do |x|
    next if x.new_record? && own[x].empty?
    r = x.id && t.unscoped.find_by(id: x.id)
    if gone.include?(x) then bad("#{tag}: removed item still there", "#{id.(x)}\n" + log.join("\n")) if r; next; end
    unless r then bad("#{tag}: item row missing (new_record? #{x.new_record?})", "#{id.(x)}\n" + log.join("\n")); next; end
    w = own[x].map(&:id).sort; g = thr ? l.where(item_id: x.id).pluck(:owner_id).sort : r.owner_id.nil? ? [] : [c[:code] ? os.find { _1.code == r.owner_id }&.id : r.owner_id.to_i]
    bad("#{tag}: owner", "#{id.(x)} want #{w} row #{g}\n" + log.join("\n")) if w != g
    bad("#{tag}: name", "#{id.(x)} want #{name[x]} row #{r.name}\n" + log.join("\n")) if r.name != name[x]
    bad("#{tag}: owner_type", "#{id.(x)} #{r.owner_type.inspect}\n" + log.join("\n")) if c[:poly] && w.any? && r.owner_type != o.name
    bad("#{tag}: links_count", "#{id.(x)} column #{r.links_count} links #{g.size}\n" + log.join("\n")) if thr && c[:bt] && r.links_count != g.size
  end
  os.each_with_index do |z, i|
    f = o.find(z.id); db = mem(c, f).map(&:id).sort; z.association(a).loaded? || next
    bad("#{tag}: counter in row", "o#{i} column #{f.items_count} rows #{db.size}\n" + log.join("\n")) if c[:counter] && f.items_count != db.size
  end
  bad("#{tag}: extra rows", "#{t.count} rows, known #{ts.count(&:id)}\n" + log.join("\n")) if t.where.not(id: ts.map(&:id)).any?
rescue StandardError => e
  bad("#{c[:kind]} error #{e.class} #{e.message[0, 60].gsub(/\d+/, "N")}", e.message + "\n" + (e.backtrace.grep(/activerecord|graph.rb/).first(5)).join("\n") + "\n" + log.join("\n"))
end
n = 0
while Time.now - T0 < LIMIT
  n += 1; round(CONF.rnd)
end
finish(n)
