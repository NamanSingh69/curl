# What a primary key subquery would do with an arbitrary `from`, and what the replacements do.
require_relative "common"
Post.insert_all!((1..5).map { |i| { id: i, title: "p#{i}" } })

def rows = Post.order(:id).pluck(:id)
def attempt(label)
  n = nil
  Post.transaction(requires_new: true) do
    begin
      got = yield
      n = "#{got.inspect}, left #{rows.size}"
    rescue => e
      n = "#{e.class}: #{e.message[0, 110].tr("\n", " ")}"
    end
    raise ActiveRecord::Rollback
  end
  puts "  #{label}: #{n}"
end

puts "== key subquery, #{Post.connection.adapter_name}, #{rows.size} posts"
inner = Post.where(id: 1)
{ "named like the table" => "(#{inner.to_sql}) posts",
  "other name" => "(#{inner.to_sql}) s",
  "without the key" => "(#{inner.select(:title).to_sql}) posts" }.each do |label, from|
  key = "SELECT posts.id FROM #{from}"
  attempt("#{label}, plain") { Post.where("posts.id IN (#{key})").delete_all }
  attempt("#{label}, wrapped") { Post.where("posts.id IN (SELECT id FROM (#{key}) t)").delete_all }
end
puts "== replacements"
rel = Post.from(Post.where(id: [1, 2]), :posts)
attempt("where(id: rel.ids)") { Post.where(id: rel.ids).delete_all }
attempt("where(id: rel)") { Post.where(id: rel).delete_all }
attempt("where(id: rel) in_batches") { Post.where(id: rel).in_batches(of: 1).delete_all }
attempt("unnamed, where(id: rel.ids)") { Post.where(id: Post.from(Post.where(id: [1, 2])).ids).delete_all }
attempt("unnamed, where(id: rel)") { Post.where(id: Post.from(Post.where(id: [1, 2]))).delete_all }
attempt("rel.in_batches") { rel.in_batches(of: 1).delete_all }
attempt("rel.in_batches use_ranges") { rel.in_batches(of: 1, use_ranges: true).delete_all }
attempt("rel.destroy_all") { rel.destroy_all.size }
puts "== default scope that only adds a column"
class Ranked < AR
  self.table_name = "posts"
  default_scope { from(unscoped.select("posts.*, posts.id * 2 AS twice"), :posts) }
end
class Writer < AR
  self.table_name = "authors"
  has_many :rankeds, foreign_key: :author_id, dependent: :delete_all
end
ActiveRecord.deprecator.behavior = ->(m, *) { puts "    WARNING #{m[21, 60]}" }
w = Writer.create!(name: "w"); Ranked.unscoped.where(id: [1, 2]).update_all(author_id: w.id)
attempt("record.update!") { Ranked.find(1).update!(title: "x") }
attempt("record.update_columns") { Ranked.find(1).update_columns(title: "x") }
attempt("record.increment!") { Ranked.find(1).increment!(:hits) }
attempt("record.destroy") { Ranked.find(1).destroy.id }
attempt("where(id: 1).delete_all") { Ranked.where(id: 1).delete_all }
attempt("association.delete_all") { w.rankeds.delete_all.size }
attempt("owner.destroy") { w.destroy.id }
