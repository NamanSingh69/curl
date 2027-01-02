# frozen_string_literal: true
# Random operations in nested transactions; live objects against the rows.
require_relative "common"
ActiveRecord::Schema.define do
  create_table(:parents, force: true) { |t| t.string :name; t.integer :score; t.integer :kids_count, default: 0; t.timestamps null: true }
  create_table(:kids, force: true) { |t| t.integer :parent_id; t.string :name; t.integer :score; t.integer :hits, default: 0; t.datetime :seen_at; t.timestamps null: true }
  create_table(:cells, primary_key: [:a, :b], force: true) { |t| t.integer :a; t.integer :b; t.string :name; t.integer :score; t.integer :hits, default: 0; t.timestamps null: true }
end
class Parent < ActiveRecord::Base; end
class Kid < ActiveRecord::Base; end
class Cell < ActiveRecord::Base; end
EV = []; Boom = Class.new(StandardError); $fail = nil
[Parent, Kid, Cell].each do |k|
  k.class_eval do
    after_commit { EV << [object_id, _transaction_actions] }
    after_rollback { EV << [object_id, :rollback] }
    after_save { if $fail == :raise then raise Boom elsif $fail == :abort then throw :abort elsif $fail == :rb then raise ActiveRecord::Rollback end }
    after_destroy { if $fail == :raise then raise Boom elsif $fail == :abort then throw :abort end }
  end
end
Parent.has_many :kids
Kid.belongs_to :parent, optional: true, counter_cache: true, touch: true
$seq = 0
def row(o) = o.class.unscoped.where(o.class.primary_key.is_a?(Array) ? { a: o.a, b: o.b } : { id: o.id }).take
def nm = "n#{$seq += 1}"
def step(objs, log)
  o = objs.rnd; i = objs.index(o)
  op = %i[new save save change change update update_columns increment touch touch_at destroy delete reload update_attribute fail_save fail_destroy lock reparent create_kid toggle chg_back inc_mem].rnd
  return if o.frozen? && !%i[new create_kid].include?(op)
  l = ->(s) { log << s }
  case op
  when :new then return if objs.size > 7; k = [Parent, Kid, Cell].rnd; x = k.new(name: nm); if k == Cell then x.a = 1; x.b = $seq; end; objs << x; l.("o#{objs.size - 1} = #{k}.new(name: #{x.name})")
  when :save then l.("o#{i}.save"); o.save
  when :change then o.name = nm; l.("o#{i}.name = #{o.name}"); if yes(0.3) then o.score = R.rand(5); l.("o#{i}.score = #{o.score}"); end
  when :chg_back then return unless o.persisted?; v = o.name_in_database; o.name = v; l.("o#{i}.name = name_in_database #{v.inspect}")
  when :update then v = nm; l.("o#{i}.update(name: #{v})"); o.update(name: v)
  when :update_columns then return if yes(0.9); return unless o.persisted?; v = nm; l.("o#{i}.update_columns(name: #{v})"); o.update_columns(name: v)
  when :update_attribute then v = R.rand(9); l.("o#{i}.update_attribute(:score, #{v})"); o.update_attribute(:score, v)
  when :increment then return if yes(0.9); return unless o.persisted? && !o.is_a?(Parent); l.("o#{i}.increment!(:hits)"); o.increment!(:hits)
  when :inc_mem then return if o.is_a?(Parent); l.("o#{i}.increment(:hits)"); o.increment(:hits)
  when :touch then return unless o.persisted?; l.("o#{i}.touch"); o.touch
  when :touch_at then return unless o.persisted? && o.is_a?(Kid); l.("o#{i}.touch(:seen_at)"); o.touch(:seen_at)
  when :destroy then return if yes(0.5); l.("o#{i}.destroy"); o.destroy
  when :delete then return if yes(0.7) || !o.persisted? || o.is_a?(Parent) || o.is_a?(Kid); l.("o#{i}.delete"); o.delete
  when :reload then return unless o.persisted?; l.("o#{i}.reload"); o.reload
  when :lock then return if !o.persisted? || o.changed?; v = nm; l.("o#{i}.with_lock { update(name: #{v}) }"); o.with_lock { o.update(name: v) }
  when :toggle then return
  when :fail_save then return if yes(0.4); k = %i[raise rb].rnd; l.("o#{i}.save with #{k} in after_save"); o.name = nm if yes(0.5); l.("  (name #{o.name})"); begin; $fail = k; o.save; rescue Boom; ensure $fail = nil; end
  when :fail_destroy then return if yes(0.6) || !o.persisted?; k = %i[raise].rnd; l.("o#{i}.destroy with #{k} in after_destroy"); begin; $fail = k; o.destroy; rescue Boom; ensure $fail = nil; end
  when :reparent then return unless o.is_a?(Kid); ps = objs.grep(Parent).reject(&:destroyed?); q = (ps + [nil]).rnd; l.("o#{i}.parent = #{q ? "o#{objs.index(q)}" : "nil"}"); o.parent = q
  when :create_kid then return if objs.size > 7; q = objs.grep(Parent).select(&:persisted?).rnd; return unless q; x = Kid.new(name: nm); objs << x; l.("o#{objs.size - 1} = Kid.new(name: #{x.name}); o#{objs.index(q)}.kids << o#{objs.size - 1}"); q.kids << x
  end
end
def block(objs, log, depth)
  (1 + R.rand(4)).times do
    if depth < 3 && yes(0.3)
      new = yes(0.7); out = [:ok, :ok, :rollback, :raise].rnd; out = :ok if !new && out == :rollback && depth > 0
      log << "transaction(#{"requires_new: true" if new}) do  # ends: #{out}"
      begin
        ActiveRecord::Base.transaction(requires_new: new) { block(objs, log, depth + 1); raise ActiveRecord::Rollback if out == :rollback; raise Boom if out == :raise }
      rescue Boom
        log << "  (rescued)"
        raise if !new && depth > 0 
      end
      log << "end"
    else step(objs, log) end
  end
end
def compare(objs, log, stage)
  objs.each_with_index do |o, i|
    w = "o#{i} #{o.class}"
    r = o.is_a?(Cell) || o.id ? row(o) : nil
    if o.persisted? != !r.nil? then bad("#{stage}: persisted? #{o.persisted?} new_record? #{o.new_record?} destroyed? #{o.destroyed?}, row #{!r.nil?}", "#{w}\n" + log.join("\n")); return false; end
    next unless r
    o.attribute_names.each do |a|
      next if o.is_a?(Parent) && %w[kids_count updated_at].include?(a)
      d = o.attribute_in_database(a)
      if d != r[a] then bad("#{stage}: attribute_in_database #{o.class}.#{a}", "#{w} object #{d.inspect} row #{r[a].inspect} changes #{o.changes_to_save}\n" + log.join("\n")); return false; end
    end
  end
  Parent.all.each { |p| n = Kid.where(parent_id: p.id).count; if p.kids_count != n then bad("#{stage}: counter in row", "Parent #{p.id}: column #{p.kids_count}, kids #{n}\n" + log.join("\n")); return false; end }
  true
end
n = 0
while Time.now - T0 < LIMIT
  n += 1; [Parent, Kid, Cell].each { |k| k.unscoped.delete_all }; $seq = 0
  objs = [Parent.create!(name: nm), Kid.create!(name: nm), Cell.create!(a: 1, b: 0, name: nm)]; log = ["o0 = Parent.create!; o1 = Kid.create!; o2 = Cell.create!(a: 1, b: 0)"]
  if yes(0.5) then objs[1].update!(parent: objs[0]); log << "o1.update!(parent: o0)"; end
  begin
    ok = true
    3.times do
      before = objs.to_h { |o| [o.object_id, o.persisted?] }; EV.clear; log << "# ---- outer"
      log << "transaction do"; out = [:ok, :ok, :rollback].rnd; dbb = [Parent, Kid, Cell].to_h { |k| [k, k.unscoped.all.map(&:attributes)] }
      begin; ActiveRecord::Base.transaction { block(objs, log, 1); raise ActiveRecord::Rollback if out == :rollback }; rescue Boom; out = :rollback; end
      log << "end # #{out}"
      if out == :rollback && dbb != [Parent, Kid, Cell].to_h { |k| [k, k.unscoped.all.map(&:attributes)] } then bad("rows after rollback", log.join("\n")); end
      ok = compare(objs, log, "after tx"); break unless ok
      objs.each_with_index do |o, i|
        ev = EV.select { _1[0] == o.object_id }.map(&:last); cm = ev - [:rollback]; b = before[o.object_id] || false; a = o.persisted?
        want = if out == :rollback then [[]] elsif !b && a then [[[:create]]] elsif b && !a then [[[:destroy]]] elsif !b then nil else [[], [[:update]]] end
        if want && !want.include?(cm) then bad("after_commit #{b}->#{a} #{out} got #{cm}", "o#{i} #{o.class}\n" + log.join("\n")); end
        if cm.size > 1 then bad("after_commit twice", "o#{i} #{ev}\n" + log.join("\n")); end
      end
    end
    next unless ok
    want = objs.map { |o| o.attributes.except("updated_at", "created_at", "id", "lock_version", "kids_count") }
    objs.each_with_index { |o, i| next if o.destroyed?; log << "o#{i}.save!  # final"; o.save! }
    next unless compare(objs, log, "final")
    objs.each_with_index do |o, i|
      next if o.destroyed?
      r = row(o).attributes; w = want[i]; w = w.except("parent_id")
      w.each { |a, v| if r[a] != v then bad("final save lost #{o.class}.#{a}", "o#{i} object #{v.inspect} row #{r[a].inspect}\n" + log.join("\n")); end }
      if o.is_a?(Kid) && o.parent && o.parent.persisted? && r["parent_id"] != o.parent.id then bad("final save lost parent", "o#{i}\n" + log.join("\n")); end
    end
  rescue StandardError => e
    bad("error #{e.class} #{e.message[0, 60].gsub(/\d+/, "N")}", e.message + "\n" + (e.backtrace.grep(/activerecord|tx.rb/).first(4)).join("\n") + "\n" + log.join("\n"))
  end
end
finish(n)
