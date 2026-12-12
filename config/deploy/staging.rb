server 'api-staging.goodcity.hk', user: 'deployer', roles: %w{web app db}
set :branch, ENV['BRANCH'] || 'master'