source ./rails_env.sh
cat > p.rb <<'E'
require "active_record"; A = ENV["ADAPTER"]
ActiveRecord::Base.establish_connection(case A when "sqlite3" then {adapter: A, database: ":memory:"} when "postgresql" then {adapter: A, host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"} else {adapter: A, host: "127.0.0.1", username: "root", password: "", database: "fuzz"} end)
p A, ActiveRecord::Base.connection.select_value("select 1+1"), ActiveRecord.version.to_s
E
for a in $DBS; do ADAPTER=$a bundle exec ruby p.rb; done
full_bundle; time rails_test sqlite3 test/cases/relation/where_chain_test.rb | tail -5
rails_test postgresql test/cases/relation/where_chain_test.rb | tail -3; rails_test trilogy test/cases/relation/where_chain_test.rb | tail -3
