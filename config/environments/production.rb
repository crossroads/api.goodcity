Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.cache_classes = true

  # Eager load code on boot. This eager loads most of Rails and
  # your application in memory, allowing both threaded web servers
  # and those relying on copy on write to perform better.
  # Rake tasks automatically ignore this option for performance.
  config.eager_load = true

  # Full error reports are disabled and caching is turned on.
  config.consider_all_requests_local       = false
  config.action_controller.perform_caching = true

   # Ensures that a master key has been made available in either ENV["RAILS_MASTER_KEY"]
  # or in config/master.key. This key is used to decrypt credentials (and other encrypted files).
  # config.require_master_key = true

  # Disable Rails's static asset server (Apache or nginx will already do this).
  config.serve_static_files = false
   # Compress JavaScripts and CSS.
   config.assets.js_compressor = :uglifier
   # config.assets.css_compressor = :sass

   # Do not fallback to assets pipeline if a precompiled asset is missed.
   config.assets.compile = false

   # `config.assets.precompile` and `config.assets.version` have moved to config/initializers/assets.rb

   # Enable serving of images, stylesheets, and JavaScripts from an asset server.
   # config.action_controller.asset_host = 'http://assets.example.com'

  # Specifies the header that your server uses for sending files.
  # config.action_dispatch.x_sendfile_header = 'X-Sendfile' # for Apache
  # config.action_dispatch.x_sendfile_header = 'X-Accel-Redirect' # for NGINX


  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  # config.force_ssl = true

  # Set to :debug to see everything in the log.
  config.log_level = :info

  # Prepend all log lines with the following tags.
  # config.log_tags = [ :subdomain, :uuid ]

  # Use a different logger for distributed setups.
  # config.logger = ActiveSupport::TaggedLogging.new(SyslogLogger.new)

  # Configure Redis e.g. ENV['REDIS_URL']=rediss://:<password>@<url to redis cache>:<port>/<database>
  config.cache_store = :redis_cache_store, { url: ENV.fetch('REDIS_URL', 'redis://localhost:6379'), protocol: 2 } # RESP2, as before redis-rb 6

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.action_controller.asset_host = "http://assets.example.com"

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false
  
  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Send deprecation notices to registered listeners.
  config.active_support.deprecation = :notify

  # Disable automatic flushing of the log to improve performance.
  # config.autoflush_log = false

  # Use default logging formatter so that PID and timestamp are not suppressed.
  config.log_formatter = ::Logger::Formatter.new

  # Use a different logger for distributed setups.
  # require 'syslog/logger'
  # config.logger = ActiveSupport::TaggedLogging.new(Syslog::Logger.new 'app-name')

  # JSON-lines logger for Rails.logger.info(...) - takes hash or string args.
  # Set it here as config.logger (not by assigning Rails.logger in an initializer) so Rails wraps it in an
  # ActiveSupport::BroadcastLogger; `rails console` calls Rails.logger.broadcast_to and fails on a plain Logger.
  logger = ActiveSupport::Logger.new(Rails.root.join("log", "#{Rails.env}.log"), level: :info)
  logger.formatter = ->(severity, time, progname, msg = '') {
    return '' if msg.blank?
    log_hash = {}
    log_hash['time'] = time.iso8601(3)
    log_hash['level'] = severity
    log_hash['progname'] = progname if progname.present?
    log_hash['msg'] = msg # string or hash
    "#{log_hash.to_json}\n"
  }
  config.logger = logger

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # ActionMailer Configs
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: ENV['SMTP_ADDRESS'],
    port: ENV['SMTP_PORT'],
    domain: ENV['SMTP_DOMAIN'],
    user_name: ENV['SMTP_USERNAME'],
    password: ENV['SMTP_PASSWORD'],
    authentication: ENV['SMTP_AUTHENTICATION'],
    enable_starttls_auto: ENV['SMTP_STARTTLS'] == 'true'
  }

  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.perform_deliveries = true
end
