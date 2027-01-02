# frozen_string_literal: true
require "active_record"; require "set"; require "logger"
A = ENV.fetch("ADAPTER", "sqlite3"); SEED = (ENV["SEED"] || rand(10**6)).to_i; R = Random.new(SEED); T0 = Time.now; LIMIT = (ENV["SECS"] || 120).to_i
ActiveRecord::Base.establish_connection(case A
  when "sqlite3" then { adapter: "sqlite3", database: ":memory:" }
  when "postgresql" then { adapter: "postgresql", host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres" }
  else { adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz" } end)
ActiveRecord::Schema.verbose = false
class Array; def rnd = empty? ? nil : self[R.rand(size)]; end
def yes(p) = R.rand < p
SEEN = Hash.new(0)
def bad(kind, text)
  SEEN[kind] += 1; return if SEEN[kind] > 2
  puts "BAD #{kind}\n#{text}\n\n"
end
def finish(n) = puts("RESULT #{File.basename($0)} #{A} seed #{SEED}: #{n} rounds, kinds #{SEEN.inspect[0, 3000]}")
