# frozen_string_literal: true
# Is the model found for a name the model of the table that gets the name in SQL?
require "active_record"; require "logger"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:"); ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:roots) { |t| t.integer :a_id; t.integer :b_id; t.integer :state }
  create_table(:as) { |t| t.integer :root_id; t.integer :owner_id; t.integer :b_id; t.integer :state }
  create_table(:bs) { |t| t.integer :root_id; t.integer :owner_id; t.integer :a_id; t.integer :state }
  create_table(:users) { |t| t.integer :a_id; t.integer :owner_id; t.integer :state }
  create_table(:companies) { |t| t.integer :b_id; t.integer :owner_id; t.integer :state }
end
class Root < ActiveRecord::Base; has_many :as, class_name: "Aa"; has_many :bs, class_name: "Bb"; has_many :a_owners, through: :as, source: :owner; end
class Aa < ActiveRecord::Base; self.table_name = "as"; belongs_to :owner, class_name: "User"; belongs_to :b, class_name: "Bb"; enum :state, {a1: 0, a2: 1}; end
class Bb < ActiveRecord::Base; self.table_name = "bs"; belongs_to :owner, class_name: "Company"; belongs_to :a, class_name: "Aa"; enum :state, {b1: 0, b2: 1}; end
class User < ActiveRecord::Base; belongs_to :owner, class_name: "Company"; has_many :as, class_name: "Aa"; has_many :bs, through: :as, source: :b; enum :state, {u1: 0, u2: 1}; end
class Company < ActiveRecord::Base; belongs_to :owner, class_name: "User"; has_many :bs, class_name: "Bb"; enum :state, {c1: 0, c2: 1}; end
R = Random.new((ENV["SEED"] || 7).to_i); class Array; def rnd = self[R.rand(size)]; end
def tree(k, d) = k.reflect_on_all_associations.map(&:name).sample(1 + R.rand(2), random: R).to_h { |n| [n, d > 0 && R.rand < 0.7 ? tree(k.reflect_on_association(n).klass, d - 1) : {}] }
n = bad = skip = none = err = 0; shown = 0
20000.times do
  q = Root.all; t = +"Root"
  (1 + R.rand(3)).times { m = %i[joins left_joins eager_load includes].rnd; x = tree(Root, 2); q = q.public_send(m, x); t << ".#{m}(#{x})" }
  name = %w[owner a b as bs].rnd
  next if Root.reflect_on_association(name)
  klass = q.send(:lookup_table_klass_from_join_dependencies, name)
  (none += 1; next) unless klass
  rel = q.where(name => {state: 1}); sql = begin; rel.to_sql; rescue StandardError; err += 1; next; end
  got = sql[/JOIN "(\w+)" AS "#{name}" /, 1] || sql[/JOIN "(#{name})" ON/, 1]
  (skip += 1; next) unless got
  n += 1
  if got != klass.table_name then bad += 1; (shown += 1; puts "DIFF #{t} name #{name}: model #{klass}, joined #{got}\n   #{sql[0, 700]}") if shown < 6 end
end
puts "RESULT compared #{n}, different #{bad}, no alias in SQL #{skip}, name unknown #{none}, sql error #{err}"
