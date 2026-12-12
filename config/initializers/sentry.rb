Sentry.init do |config|
  config.breadcrumbs_logger = [:active_support_logger, :http_logger]
  # Set traces_sample_rate to 1.0 to capture 100%
  # of transactions for performance monitoring.
  # We recommend adjusting this value in production.
  config.traces_sample_rate = 0.5

  # sentry-rails 7 ships Rails' structured logs to Sentry by default. Keep application logs (which can carry
  # mobiles, names and pins) on our own hosts, as they were before the upgrade.
  config.rails.structured_logging.enabled = false

  # Scrub user-supplied data using the keys in config/initializers/filter_parameter_logging.rb.
  #
  # sentry-ruby 6+ drops any event for which before_send returns a Hash, so filter the event in place and return
  # it. (The old hook filtered `event.to_hash` wholesale, which also blanked the exception itself, because
  # :value matches its "values" key.)
  filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
  filter_hash = ->(hash) { hash.is_a?(Hash) ? filter.filter(hash) : hash }

  config.before_send = lambda do |event, _hint|
    event.user     = filter_hash.call(event.user)
    event.extra    = filter_hash.call(event.extra)
    event.contexts = filter_hash.call(event.contexts)
    event.tags     = filter_hash.call(event.tags)

    if (request = event.request)
      request.data    = filter_hash.call(request.data)
      request.headers = filter_hash.call(request.headers)
      request.cookies = filter_hash.call(request.cookies)
      if request.query_string.is_a?(String) && request.query_string.present?
        request.query_string = filter.filter(Rack::Utils.parse_nested_query(request.query_string)).to_query
      end
    end

    event.breadcrumbs&.each { |crumb| crumb.data = filter_hash.call(crumb.data) }
    event
  end

  # filter out SQL queries from spans with sensitive data
  config.before_send_transaction = lambda do |event, hint|
    event.spans.each do |span|
      span[:description] = '<FILTERED>' if span[:op].start_with?('db')
    end
    event
  end
end
