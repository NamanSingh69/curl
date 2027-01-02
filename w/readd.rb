# frozen_string_literal: true
if ENV["RELEASE"]
  require "bundler/inline"
  gemfile(true, quiet: true) { source "https://rubygems.org"; gem "activerecord", ENV["RELEASE"]; gem "sqlite3" }
end
require "active_record"
A = ENV.fetch("ADAPTER", "sqlite3")
ActiveRecord::Base.establish_connection(case A
  when "sqlite3" then { adapter: "sqlite3", database: ":memory:" }
  when "postgresql" then { adapter: "postgresql", host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres" }
  else { adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz" } end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:playlists, force: true) { |t| t.string :name; t.integer :songs_count, default: 0 }
  create_table(:songs, force: true) { |t| t.integer :playlist_id; t.string :title }
  create_table(:covers, force: true) { |t| t.integer :playlist_id; t.string :title }
  create_table(:entries, force: true) { |t| t.integer :playlist_id; t.integer :song_id }
end
class Playlist < ActiveRecord::Base; has_many :songs; has_one :cover; has_many :entries; has_many :listed, through: :entries, source: :song; end
class Song < ActiveRecord::Base; belongs_to :playlist, optional: true; end
class CPlaylist < ActiveRecord::Base; self.table_name = "playlists"; has_many :songs, class_name: "CSong", foreign_key: :playlist_id; end
class CSong < ActiveRecord::Base; self.table_name = "songs"; belongs_to :playlist, class_name: "CPlaylist", counter_cache: :songs_count, optional: true; end
class CPlaylist; has_many :songs, class_name: "CSong", foreign_key: :playlist_id, counter_cache: :songs_count, inverse_of: :playlist; end
class Cover < ActiveRecord::Base; belongs_to :playlist, optional: true; end
class Entry < ActiveRecord::Base; belongs_to :playlist; belongs_to :song; end
puts "#{A} ActiveRecord #{ActiveRecord.version}"
S = []; ActiveSupport::Notifications.subscribe("sql.active_record") { |*, p| S << [p[:sql], (p[:type_casted_binds].respond_to?(:call) ? p[:type_casted_binds].call : p[:type_casted_binds])] unless p[:name] == "SCHEMA" || p[:sql] =~ /BEGIN|COMMIT|SELECT/ }
def check(name, k = Playlist, as = :songs, want = 2)
  pl = k.create!(name: "p"); s = %w[a b].map { |t| (as == :covers ? Cover : k == CPlaylist ? CSong : Song).create!(title: t) }; S.clear
  r = yield(pl, s); q = S.dup; f = k.find(pl.id)
  db = as == :covers ? [f.cover].compact : f.public_send(as).to_a
  puts "#{db.size == want ? "ok   " : "WRONG"} #{name}: returned #{r.inspect[0, 60]}, in memory #{as == :covers ? pl.cover&.title.inspect : pl.public_send(as).map(&:title)}, after reload #{db.map(&:title)}#{" counter #{f.songs_count}" if k == CPlaylist}"
  q.each { |sql, b| puts "        #{sql[0, 170]} #{b.inspect}" } if db.size != want
rescue StandardError => e
  puts "ERROR #{name}: #{e.class} #{e.message[0, 200]}"
end
check("1 clear, then << the same songs") { |p, s| p.songs << s; p.songs.clear; (p.songs << s).size }
check("2 songs = [], then songs = the same") { |p, s| p.songs = s; p.songs = []; (p.songs = s).size }
check("3 delete(song), then << it") { |p, s| p.songs << s; p.songs.delete(s[0]); (p.songs << s[0]).size }
check("4 delete(song), then song.update!(playlist: p)") { |p, s| p.songs << s; p.songs.delete(s[0]); s[0].update!(playlist: p) }
check("5 delete(song), then song.update!(playlist_id: p.id)") { |p, s| p.songs << s; p.songs.delete(s[0]); s[0].update!(playlist_id: p.id) }
check("6 kept = p.songs.to_a; p.songs.clear; p.songs = kept") { |p, s| p.songs << s; p = Playlist.find(p.id); kept = p.songs.to_a; p.songs.clear; (p.songs = kept).size }
check("7 destroy/delete rolled back, then << (must stay)") { |p, s| p.songs << s; Playlist.transaction { p.songs.delete(s[0]); raise ActiveRecord::Rollback }; p.songs.reset; p.songs.size }
check("8 with a counter: delete, then <<", CPlaylist) { |p, s| p.songs << s; p.songs.delete(s[0]); (p.songs << s[0]).size }
check("9 with a counter: delete, then the song goes to another playlist", CPlaylist, :songs, 1) { |p, s| p.songs << s; p.songs.delete(s[0]); q = CPlaylist.create!(name: "q"); q.songs << s[0]; p "first #{CPlaylist.find(p.id).songs_count} second #{CPlaylist.find(q.id).songs_count}" }
check("10 has_one: cover = nil, cover = the same", Playlist, :covers, 1) { |p, s| p.cover = s[0]; p.cover = nil; p.cover = s[0]; 1 }
check("11 through: clear, then << the same", Playlist, :listed) { |p, s| p.listed << s; p.listed.clear; (p.listed << s).size }
check("12 ids: song_ids = [], then the same") { |p, s| p.songs << s; p.song_ids = []; p.song_ids = s.map(&:id) }
check("13 loaded song after the delete: playlist_id", Playlist, :songs, 1) { |p, s| p.songs << s; p.songs.delete(s[0]); s[0].playlist_id }
