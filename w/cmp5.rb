rd = ->(f) { File.readlines(f, chomp: true).to_h { |l| a = l.split("\t", -1); [a[0], a[1..]] } }
show = ->(t, l) { puts "  #{t}: #{l.size}  #{l.sort_by { |x| x[0].size }.first(9).map { |n, a, b| "#{n} main=#{a.join("/")} new=#{b.join("/")}" }.join(" | ")}" }
%w[Post NPost LPost].each do |k|
  m = rd.("all-main-#{k}"); n = rd.("all-new-#{k}"); puts "#{k}: #{m.size} sequences (after rollback / db real mem / db real mem after one more)"
  wrong = ->(h) { h.count { |_, r| r.size > 1 && (r[1] != r[2] || r[4] != r[5]) } }
  puts "  database wrong: main #{wrong.(m)}, new #{wrong.(n)}; without an assigned value: new #{wrong.(n.reject { |s, _| s.split(":", 2)[1].include?("s") })}"
  all = m.map { |s, r| [s, r, n[s]] }
  show.("result differs by an error", all.select { |_, a, b| (a.size == 1) != (b.size == 1) })
  both = all.select { |_, a, b| a.size > 1 && b.size > 1 }.map { |s, a, b| [s, a, b, a.map(&:to_i), b.map(&:to_i)] }
  e = ->(r, i) { (r[i] - r[i + 1]).abs }; g = ->(r, i) { (r[i + 2] - r[i]).abs }
  show.("DATABASE worse", both.select { |_, _, _, a, b| e.(b, 1) > e.(a, 1) || e.(b, 4) > e.(a, 4) })
  show.("database as good, MEMORY worse", both.select { |_, _, _, a, b| e.(b, 1) == e.(a, 1) && e.(b, 4) == e.(a, 4) && (g.(b, 1) > g.(a, 1) || g.(b, 4) > g.(a, 4)) })
  show.("value after the rollback further from 0, none assigned", both.select { |s, _, _, a, b| !s.split(":", 2)[1].include?("s") && b[0].abs > a[0].abs })
end
%w[Post NPost].each do |k|
  m = rd.("app-main-#{k}"); n = rd.("app-new-#{k}")
  all = m.map { |s, r| [s, r, n[s]] }
  puts "#{k} with increment!/update_columns (wanted/got): #{m.size}, wrong: main #{m.count { |_, r| r[0] != r[1] }}, new #{n.count { |_, r| r[0] != r[1] }}"
  show.("RIGHT on main, WRONG now", all.select { |_, a, b| a[0] == a[1] && b[0] != b[1] })
end
%w[Post NPost].each do |k|
  m = rd.("rnd-main-#{k}"); n = rd.("rnd-new-#{k}"); all = m.map { |s, r| [s, r, n[s]] }
  puts "#{k} random long: #{m.size}, wrong main #{m.count { |_, r| r[0] != r[1] }}, new #{n.count { |_, r| r[0] != r[1] }}"
  show.("WRONG now", all.select { |_, a, b| b[0] != b[1] }); show.("RIGHT on main, WRONG now", all.select { |_, a, b| a[0] == a[1] && b[0] != b[1] })
end
%w[Post NPost].each do |k|
  m = rd.("app-main-#{k}"); n = rd.("app-new-#{k}")
  show.("#{k} update_columns without increment!, RIGHT on main, WRONG now", m.map { |s, r| [s, r, n[s]] }.select { |s, a, b| !s.include?("a") && a[0] == a[1] && b[0] != b[1] })
end
