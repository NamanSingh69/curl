# frozen_string_literal: true
require "active_record"; require "bigdecimal"
A = ENV["ADAPTER"]
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:authors, force: true) { |t| t.string :name; t.integer :grade; t.integer :status }
  create_table(:posts, force: true) { |t| t.integer :author_id; t.integer :editor_id; t.integer :score; t.string :title; t.integer :status; t.boolean :spam, default: false; t.integer :hits, default: 0 }
  create_table(:comments, force: true) { |t| t.integer :post_id; t.integer :score; t.integer :status }
  create_table(:tags, force: true) { |t| t.string :name; t.integer :score }
  create_table(:tagsposts, force: true) { |t| t.integer :post_id; t.integer :tag_id }
end
class AR < ActiveRecord::Base; self.abstract_class = true; end
class Author < AR; has_many :posts; enum :status, { on: 0, off: 1, gone: 2 }, prefix: true; end
class Post < AR; belongs_to :author, optional: true; belongs_to :editor, class_name: "Author", optional: true; has_many :comments; has_many :links, class_name: "Link"; has_many :tags, through: :links; enum :status, { draft: 0, live: 1, dead: 2 }; end
class Comment < AR; belongs_to :post, optional: true; enum :status, { ok: 2, bad: 1, ugly: 0 }, prefix: true; end
class Tag < AR; end
class Link < AR; self.table_name = "tagsposts"; belongs_to :post; belongs_to :tag; end
SQL = []; ActiveSupport::Notifications.subscribe("sql.active_record") { |*, p| SQL << p[:sql] + (p[:type_casted_binds].respond_to?(:call) ? p[:type_casted_binds].call : p[:type_casted_binds]).inspect unless p[:name] == "SCHEMA" || p[:sql] =~ /SAVEPOINT|BEGIN|ROLLBACK|COMMIT|START TRANS/ }
