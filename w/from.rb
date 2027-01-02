# What a primary key subquery would do with an arbitrary `from`, and what the replacements do.
require_relative "common"
Post.insert_all!((1..5).map { |i| { id: i, title: "p#{i}" } })

def rows = Post.order(:id).pluck(:id)
def try(label)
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
  try("#{label}, plain") { Post.where("posts.id IN (#{key})").delete_all }
  try("#{label}, wrapped") { Post.where("posts.id IN (SELECT id FROM (#{key}) t)").delete_all }
end
puts "== replacements"
rel = Post.from(Post.where(id: [1, 2]), :posts)
try("where(id: rel.ids)") { Post.where(id: rel.ids).delete_all }
try("where(id: rel)") { Post.where(id: rel).delete_all }
try("where(id: rel) in_batches") { Post.where(id: rel).in_batches(of: 1).delete_all }
try("unnamed, where(id: rel.ids)") { Post.where(id: Post.from(Post.where(id: [1, 2])).ids).delete_all }
try("unnamed, where(id: rel)") { Post.where(id: Post.from(Post.where(id: [1, 2]))).delete_all }
try("rel.in_batches") { rel.in_batches(of: 1).delete_all }
try("rel.in_batches use_ranges") { rel.in_batches(of: 1, use_ranges: true).delete_all }
try("rel.destroy_all") { rel.destroy_all.size }
