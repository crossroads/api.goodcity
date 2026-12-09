lock "~> 3.20"

set :whenever_identifier, -> { "#{fetch(:application)}_#{fetch(:stage)}" }

set :application, 'goodcity_server'
set :repo_url, 'git@github.com:crossroads/api.goodcity.git'
set :deploy_to, '/opt/rails/goodcity_server'
set :linked_files, %w{ config/database.yml .env }
set :linked_dirs, %w{log tmp/pids tmp/cache}
set :bundle_binstubs, nil
set :bundle_version, 4   # capistrano-bundler: use `bundle config set` (Bundler 4 deprecates the bare form)
set :rvm_ruby_version, '3.4.13'

namespace :deploy do
  desc 'Restart application'
  task :restart do
    on roles(:app), in: :sequence, wait: 5 do
      execute :touch, release_path.join('tmp/restart.txt')
    end
  end

  task :clear_cache do
    on roles(:app) do |host|
      with rails_env: fetch(:rails_env) do
        within current_path do
          execute :rake, "tmp:cache:clear"
        end
      end
    end
  end

  after :publishing, :restart
  after :restart, :clear_cache
end

namespace :pg do
  desc "Bundle config setup for install 'pg' gem"
  task :config do
    on roles(:app) do
      within deploy_path do
        execute :bundle, "config build.pg --with-pg-config=/usr/pgsql-9.4/bin/pg_config"
      end
    end
  end
end
