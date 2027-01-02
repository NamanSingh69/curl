ENV["RELEASE"] ||= nil
src = File.read("counter.rb").split("check(\"1 new post").first
eval(src)
go = ->(p) { p.update!(title: p.title + "b"); p.comments.create!(body: "x") }
check("E1 existing post: update! + comments.create!, two attempts rolled back, third stays") { p = Post.create!(title: "a"); 2.times { rolled { go.(p) } }; p.comments.reset; go.(p); p }
check("E2 the same, comments not reset") { p = Post.create!(title: "a"); 2.times { rolled { go.(p) } }; go.(p); p }
check("E3 in an outer transaction with savepoints") { p = Post.create!(title: "a"); Post.transaction { 2.times { rolled(requires_new: true) { go.(p) } }; p.comments.reset; go.(p) }; p }
check("E4 first attempt create!, second save! (stores the comment), third save!") { p = Post.create!(title: "a"); Post.transaction { rolled(requires_new: true) { p.comments.create!(body: "x") }; rolled(requires_new: true) { p.save! }; p.comments.create!(body: "y") }; p }
check("E5 first save!, then create!, savepoint released and rolled back outside") { p = Post.create!(title: "a"); rolled { Post.transaction(requires_new: true) { p.save!; p.comments.create!(body: "x") } }; p.comments.reset; p.comments.create!(body: "y"); p }
check("E6 create! after a rolled back update!+create! on a comment with post:") { p = Post.create!(title: "a"); rolled { p.update!(title: "b"); Comment.create!(post: p, body: "x") }; Comment.create!(post: p, body: "x"); p }
