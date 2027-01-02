source ./rails_env.sh
for a in $DBS; do ADAPTER=$a timeout 400 bundle exec ruby probe1.rb; done
