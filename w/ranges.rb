require_relative "common"
Post.insert_all!((1..5).map { |i| { id: i, title: "p#{i}" } })
rel = Post.from(Post.where(id: [1, 3, 5]), :posts)
[{}, { use_ranges: true }].each do |o|
  Post.transaction { rel.in_batches(of: 2, **o).delete_all; puts "in_batches #{o}: left #{Post.order(:id).ids}, expected [2, 4]"; raise ActiveRecord::Rollback }
end
Post.transaction { Post.where(id: rel.ids).in_batches(of: 2).delete_all; puts "where(id: rel.ids).in_batches: left #{Post.order(:id).ids}"; raise ActiveRecord::Rollback }
puts "read: where(id: unnamed from) #{Post.where(id: Post.from(Post.where(id: [1, 3]))).order(:id).ids}, expected [1, 3] or an error"
