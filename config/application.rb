require_relative 'boot'

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"  # unused: no attachments or tables; also removes /rails/active_storage routes
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_view/railtie"
# require "action_cable/engine"
require "sprockets/railtie"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module GoodCityServer
  class Application < Rails::Application
    # Framework defaults. Until this upgrade the app had no load_defaults at all (Rails 5.0-era behaviour plus
    # config/initializers/new_framework_defaults_5_2.rb).
    #
    # 7.0 notes: SHA256 digests change cache keys/ETags once (cold cache after deploy); partial_inserts = false
    # means a column must be listed in `ignored_columns` (and deployed) before a migration drops it.
    config.load_defaults 7.2

    # Deliberately kept legacy defaults (see doc/upgrade/ruby-3.4-rails-8.1.md):
    #
    # Requiring every belongs_to would add presence validations to ~140 associations, and legacy (Stockit-era)
    # rows with null foreign keys would then fail to save. Opt in per association with `optional: false` instead.
    config.active_record.belongs_to_required_by_default = false
    # 6.1 defaults deliver_later onto the default queue; config/sidekiq.yml runs a dedicated `mailers` queue.
    config.action_mailer.deliver_later_queue_name = :mailers
    # 7.1 would raise when a persisted record is assigned an attr_readonly attribute. The stock app (Ember Data)
    # sends every belongsTo id when it saves a StocktakeRevision, including the read-only package_id/stocktake_id,
    # so keep ignoring those writes rather than failing every stocktake count.
    config.active_record.raise_on_assign_to_attr_readonly = false
    # 7.2 would defer jobs enqueued inside a transaction until it commits. Keep enqueueing immediately, as before;
    # Rails 8.0 makes that the default again (per-job opt-in) and deprecates this app-wide setting, so drop this
    # line at 8.0.
    config.active_job.enqueue_after_transaction_commit = :never

    # Settings in config/environments/* take precedence over those specified here.
    # Application configuration should go into files in config/initializers
    # -- all .rb files in that directory are automatically loaded.

    # Set Time.zone default to the specified zone and make Active Record auto-convert to this zone.
    # Run "rake -D time" for a list of tasks for finding time zone names. Default is UTC.
    config.time_zone = 'Hong Kong'

    # The default locale is :en and all translations from config/locales/*.rb,yml are auto loaded.
    # config.i18n.load_path += Dir[Rails.root.join('my', 'locales', '*.{rb,yml}').to_s]
    # config.i18n.default_locale = :de

    # Top-level modules (StockOperations, ...) nested under app/models/concerns; an eager-load root so they are
    # loaded at boot in production rather than autoloaded on first use.
    config.eager_load_paths << "#{Rails.root}/app/models/concerns/operations"
    config.eager_load_paths << "#{Rails.root}/lib/classes"

    # config.active_record.schema_format = :sql

    config.i18n.available_locales = ['en', 'zh-tw']

    config.filter_parameters << :otp_secret_key

    config.active_job.queue_adapter = :sidekiq

    # App settings (Twilio, JWT, Hasura, Azure hubs, ...) stay in config/secrets.yml (ERB reading ENV). Rails 7.2
    # removed Rails.configuration.x.secrets, so load the file as ordinary app config: Rails.configuration.x.secrets.
    # SECRET_KEY_BASE is read by Rails straight from ENV in deployed environments.
    config.x.secrets = config_for(:secrets)
  end
end
