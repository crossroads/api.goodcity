require 'lograge/formatters/json'

if %w(production).include?(Rails.env)

  Rails.application.configure do

    # Lograge settings
    config.lograge.enabled = true
    # config.lograge.base_controller_class = 'ActionController::API' # Required when on Rails 5
    config.lograge.custom_options = lambda do |event|
      options = event.payload.slice(:request_ip, :user_id, :app_name, :app_version)
      options.merge!(event.payload[:params].except(*%w(controller action format id))) if event.payload[:method] == "GET"
      options
    end

    config.lograge.formatter = Lograge::Formatters::Json.new

    # The JSON Rails.logger is configured in config/environments/production.rb (config.logger).

    # Turn down ActiveJob's verbose logging, and keep job arguments (which can carry personal data) out of the
    # log. (Previously done by patching ActiveJob::Logging::LogSubscriber, which Rails 7 renamed.)
    ActiveSupport.on_load :active_job do
      self.log_arguments = false
      ActiveJob::Base.logger = ActiveSupport::TaggedLogging.new(ActiveSupport::Logger.new("#{Rails.root}/log/active-job-#{Rails.env}.log", level: :warn))
    end

  end
end
