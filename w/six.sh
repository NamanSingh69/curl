source ./rails_env.sh
for a in $DBS; do ADAPTER=$a bundle exec ruby six.rb; done
mkdir old; cp six.rb old/; cd old; unset BUNDLE_GEMFILE
for v in 8.1.0 8.0.0 7.2.0 7.1.0; do AR="~> $v" SQ=">= 1.4" ruby six.rb 2>&1 | grep -E "WRONG|Error" | cut -c1-230; done
for v in 7.0.0; do AR="~> $v" SQ="~> 1.4" ruby six.rb 2>&1 | grep -E "WRONG|Error" | cut -c1-230; done
