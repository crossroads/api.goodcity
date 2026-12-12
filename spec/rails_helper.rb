# This file is copied to spec/ when you run 'rails generate rspec:install'
require 'spec_helper'
ENV["RAILS_ENV"] ||= 'test'
require 'support/env' # Must load our dummy env vars before rails
require File.expand_path('../config/environment', __dir__)
require 'rspec/rails'

require 'ffaker'
require 'webmock/rspec'
require 'paper_trail/frameworks/rspec'

require_relative "support/controller_macros"

WebMock.disable_net_connect!

# When running tests using bin/rspec (Spring), the Rails env is preloaded and stored.
# This means any secrets.yml variables that use ENV data will collect the development
# env INSTEAD of support/env file that is loaded above. To fix this, reload the
# secrets every time that rspec or bin/rspec is run.
Rails.configuration.x.secrets = Rails.application.config_for(:secrets)

# Requires supporting ruby files with custom matchers and macros, etc, in
# spec/support/ and its subdirectories. Files matching `spec/**/*_spec.rb` are
# run as spec files by default. This means that files in spec/support that end
# in _spec.rb will both be required and run as specs, causing the specs to be
# run twice. It is recommended that you do not name files matching this glob to
# end with _spec.rb. You can configure this pattern with with the --pattern
# option on the command line or in ~/.rspec, .rspec or `.rspec-local`.

Dir[Rails.root.join('spec/support/*.rb')].each { |f| require f }
Dir[Rails.root.join("spec/support/**/*.rb")].each { |f| require f }

ActiveRecord::Migration.maintain_test_schema!

RSpec.configure do |config|
  # ApplicationController sets I18n.locale from Accept-Language and never resets it; without this a zh-tw controller
  # spec leaks its locale into whichever examples run next.
  config.before(:each) { I18n.locale = I18n.default_locale }
  # Never let a frozen/travelled clock leak into later examples (some specs freeze without returning).
  config.after(:each) { Timecop.return }

  # The :test queue adapter (config/environments/test.rb) keeps jobs in memory; start every example with empty queues.
  config.before(:each) do
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    ActiveJob::Base.queue_adapter.performed_jobs.clear
  end

  Kernel.srand 852

  config.include ControllerMacros, type: :controller
  config.include MigrationHelpers, type: :migration
  config.include ActiveJob::TestHelper
  config.include LocaleSwitcher
  config.include Touch
  config.include InventoryInitializer

  config.use_transactional_fixtures = true

  config.infer_spec_type_from_file_location!

  config.include FactoryBot::Syntax::Methods

  # Apipie can record examples using "APIPIE_RECORD=examples rake"
  config.filter_run :show_in_doc => true if ENV['APIPIE_RECORD']

  FactoryBot.use_parent_strategy = false

  # Create system_user
  config.before(:suite) do
    FactoryBot.create(:user, :system)
  end

  # Clean up system_user at end of specs
  config.after(:suite) do
    User.system.destroy_all
  end

  # Default app to be 'admin' in order to not use treat_user_as_donor
  config.include ApplicationHeaders
  config.before(:each, type: :controller) do
    set_admin_app_header
  end

  # Keep RequestStore clean between specs
  config.before(:each) do
    RequestStore.clear!
  end

  config.before(:suite) do
    Time.zone = 'Hong Kong'
  end
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
