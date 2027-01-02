# frozen_string_literal: true
# Association names that are also names of other models' tables.
require "active_record"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:"); ActiveRecord::Schema.verbose = false
T = %w[roots notes remarks users]
ActiveRecord::Schema.define { T.each { |n| create_table(n) { |t| %w[root_id note_id remark_id user_id state].each { |c| t.integer c } } } }
class Root < ActiveRecord::Base; has_many :xs, class_name: "Note"; has_many :ys, class_name: "Remark"; has_many :zs, class_name: "User"; end
class Note < ActiveRecord::Base; has_many :remarks, class_name: "User"; has_many :ys, class_name: "Remark"; belongs_to :owner, class_name: "User", foreign_key: :user_id; end
class Remark < ActiveRecord::Base; has_many :users, class_name: "Note"; has_many :zs, class_name: "User"; end
class User < ActiveRecord::Base; has_many :notes, class_name: "Remark"; has_many :rs, class_name: "Remark"; has_many :ns, class_name: "Note"; end
R = Random.new(5); class Array; def rnd = self[R.rand(size)]; end
def tree(k, d) = k.reflect_on_all_associations.map(&:name).sample(1 + R.rand(2), random: R).to_h { |n| [n, d > 0 && R.rand < 0.7 ? tree(k.reflect_on_association(n).klass, d - 1) : {}] }
n = bad = none = err = skip = 0; ex = []
12000.times do
  q = Root.all; t = +"Root"
  (1 + R.rand(3)).times { m = %i[joins left_joins eager_load includes].rnd; x = tree(Root, 2); q = q.public_send(m, x); t << ".#{m}(#{x})" }
  name = %w[notes remarks users owner].rnd
  k = q.send(:lookup_table_klass_from_join_dependencies, name); (none += 1; next) unless k
  sql = begin; q.where(name => { state: 1 }).to_sql; rescue StandardError; err += 1; next; end
  got = sql[/JOIN "(\w+)" (?:AS )?"#{name}" /, 1] || sql[/JOIN "(#{name})" ON/, 1]; (skip += 1; next) unless got
  n += 1; (bad += 1; ex << "#{t} #{name}: model #{k}, joined #{got}") if got != k.table_name
end
puts "FZ compared #{n} wrong model #{bad} unknown #{none} noalias #{skip} err #{err}"; puts ex.min_by(6, &:size).map { "FZ #{_1}" }
