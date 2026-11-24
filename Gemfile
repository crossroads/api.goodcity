# frozen_string_literal: true

source 'https://rubygems.org'
ruby '3.4.13'

gem 'pg'
gem 'rails', '~> 7.2.4'
gem 'rake'

gem 'active_model_otp'
gem 'active_model_serializers', '~> 0.8.0'
gem 'active_record_union'
gem 'apipie-rails', git: "https://github.com/Apipie/apipie-rails.git", ref: "a55d836"
# apipie-rails 0.5.19 renders descriptions with RDoc::Markup::ToHtml.new(options) while controllers load (also in
# production); rdoc 8 (pulled in via irb) made that constructor keyword-only. Lift together with an apipie upgrade.
gem 'rdoc', '< 8'
gem 'bootsnap', require: false
gem 'by_star'
gem 'cancancan'
gem 'cloudinary'
# csv left Ruby's default gems in 3.4 (used by the SWD import, CSV exports and inventory importers)
gem 'csv'
gem 'dotenv-rails'
gem 'easyzpl', git: 'https://github.com/crossroads/easyzpl.git'
gem 'factory_bot_rails' # used in rake db:seed in production
gem 'fake_email_validator'
gem 'ffaker'
gem 'go_go_van_api', git: 'git@github.com:crossroads/go_go_van_api.git', branch: 'master'
gem 'http_accept_language'
gem 'jwt'
gem 'kaminari'
gem 'lograge'
gem 'loofah'
gem 'nestful'
gem 'newrelic_rpm'
gem 'nokogiri'
gem 'oj'
gem 'paper_trail'
gem 'paranoia'
gem 'puma'
# Rack 2.2 is still security-maintained and is what production runs today. apipie-rails 0.5.19 (pinned above)
# uses Rack::File, which Rack 3.1 removed; move to Rack 3 together with the apipie upgrade.
gem 'rack', '~> 2.2'
gem 'rack-cors', require: 'rack/cors'
gem 'rack-protection'
gem 'rack-timeout', require: 'rack/timeout/base'
gem 'rails-i18n'
gem 'redis' # Used for Rails cache_store
gem 'request_store'
gem 'sentry-rails'
gem 'sentry-sidekiq'
gem 'rotp'
gem 'rubyXL'
gem 'sidekiq', '<8'
# Drives every Offer/Item/Order/Package lifecycle. 0.9 (state_machines 0.20) is proven on Ruby 3.4 / Rails 8.1; the
# 0.1xx-0.2xx line is an internal rewrite and 0.300+ (Nov 2026) makes breaking changes. Revisit once 0.3xx settles.
gem 'state_machines-activerecord', '~> 0.9.0'
gem 'state_machines-activemodel', '~> 0.9.0'
gem 'state_machines', '~> 0.20.0'
gem 'traco'
gem 'twilio-ruby'
gem 'whenever', require: false
gem 'with_advisory_lock'
gem 'jsonapi-serializer'
gem 'jsonapi-serializer-formats'
gem 'azure-storage-blob'
# Rails 7 no longer bundles sprockets. Only the /swagger UI (grape-swagger-rails, dev/staging) needs it, but
# config.assets is referenced in every environment, so keep it in the default group as Rails 6.1 did.
gem 'sprockets-rails'

group :development, :staging do
  gem 'grape-swagger-rails'
end

group :development do
  gem 'annotate'
  gem 'bullet'
  gem 'foreman', require: false
  gem 'guard-rspec', require: false
  gem 'railroady'
  gem 'ruby-graphviz'
  gem 'spring'
  gem 'spring-commands-rspec', group: :development
  gem 'capistrano-rails'
  gem 'capistrano-bundler'
  gem 'capistrano-rake', require: false
  gem 'capistrano-rvm'
  gem 'ed25519'      # required for capistrano to use ssh with ed25519 keys
  gem 'bcrypt_pbkdf' # required for capistrano to use ssh with ed25519 keys
end

group :development, :test do
  gem 'byebug'
  gem 'rspec-rails'
end

group :test do
  gem 'cucumber-rails', require: false
  gem 'database_cleaner'
  gem 'email_spec'
  gem 'rails-controller-testing'
  gem 'rspec_junit_formatter'
  gem 'shoulda-callback-matchers'
  gem 'shoulda-matchers'
  gem 'timecop'
  gem 'webmock'
end
