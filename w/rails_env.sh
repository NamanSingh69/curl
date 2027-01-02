# source ./rails_env.sh : Rails main in $W/rails, gems for Active Record installed, databases running.
# DBS="sqlite3 postgresql trilogy" (default) chooses the databases. REF=<sha or branch> and REPO=<url> choose the code.
DBS=${DBS:-sqlite3 postgresql trilogy}
git clone -q --depth 50 ${REPO:-https://github.com/rails/rails} ${REF:+-b $REF} rails; git -C rails log -1 --format='rails %h %cd'
sudo apt-get -qq update >/dev/null; sudo apt-get install -y -qq libmysqlclient-dev libpq-dev libsqlite3-dev libvips-dev >/dev/null 2>&1
export PGHOST=127.0.0.1 PGUSER=postgres PGPASSWORD=pw MYSQL_HOST=127.0.0.1
case "$DBS" in *postgresql*) docker run -d -e POSTGRES_PASSWORD=pw -p 5432:5432 --name pg postgres:16 >/dev/null 2>&1;; esac
case "$DBS" in *trilogy*) sudo systemctl stop mysql; docker run -d -e MYSQL_ALLOW_EMPTY_PASSWORD=1 -p 3306:3306 --name my mysql:8.4 >/dev/null 2>&1;; esac
case "$DBS" in *postgresql*) for i in $(seq 60); do docker exec pg pg_isready -h 127.0.0.1 >/dev/null 2>&1 && break; sleep 1; done;; esac
case "$DBS" in *trilogy*) for i in $(seq 90); do mysql -uroot -h127.0.0.1 -e "create database if not exists fuzz" >/dev/null 2>&1 && break; sleep 1; done;; esac
# small bundle for probes:  cd $W; bundle exec ruby probe.rb   (Gemfile in $W/gem)
mkdir -p gem; printf 'source "https://rubygems.org"\ngem "activerecord", path: "../rails"\ngem "activesupport", path: "../rails"\ngem "activemodel", path: "../rails"\ngem "sqlite3"\ngem "pg"\ngem "trilogy"\ngem "benchmark-ips"\ngem "minitest"\n' > gem/Gemfile
export BUNDLE_GEMFILE=$W/gem/Gemfile; bundle install --quiet
# probe.rb:  require "active_record"; A = ENV.fetch("ADAPTER", "sqlite3")
#   sqlite3: {adapter: "sqlite3", database: ":memory:"}   postgresql: {adapter: "postgresql", host: "127.0.0.1", username: "postgres", password: "pw", database: "postgres"}
#   trilogy: {adapter: "trilogy", host: "127.0.0.1", username: "root", password: "", database: "fuzz"}
# The project's own tests:  rails_test sqlite3 test/cases/x_test.rb   or   rails_suite sqlite3|postgresql|trilogy  (whole Active Record suite, about 6 minutes each)
full_bundle() { ( unset BUNDLE_GEMFILE; cd $W/rails; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; bundle install --quiet ); }
rails_test() { ( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails/activerecord; a=$1; shift; case $a in postgresql) bundle exec rake db:postgresql:build >/dev/null 2>&1;; trilogy) bundle exec rake db:mysql:build >/dev/null 2>&1;; esac; ARCONN=$a bin/test "$@" ); }
rails_suite() { ( unset BUNDLE_GEMFILE; export BUNDLE_WITHOUT="doc:cable:storage:ujs:mdl"; cd $W/rails/activerecord; case $1 in postgresql) bundle exec rake db:postgresql:build >/dev/null 2>&1;; trilogy) bundle exec rake db:mysql:build >/dev/null 2>&1;; esac; bundle exec rake test:$1 ); }
