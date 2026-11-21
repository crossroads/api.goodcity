require 'rails_helper'

# config/initializers/sentry.rb scrubs PII before events leave the app. sentry-ruby 6+ silently drops an event
# whose before_send returns anything but the event, so pin both the return type and the scrubbing.
describe 'Sentry before_send (config/initializers/sentry.rb)' do
  let(:before_send) { Sentry.configuration.before_send }

  let(:event) do
    Sentry::ErrorEvent.new(configuration: Sentry.configuration).tap do |e|
      e.user  = { id: 42, mobile: '+85251111111' }
      e.extra = { pin: '1234', offer_id: 7 }
      e.rack_env = (
        Rack::MockRequest.env_for(
          '/api/v1/auth/verify?pin=1234&locale=en',
          method: 'POST',
          input: { pin: '1234', otp_auth_key: 'abc' }.to_json,
          'CONTENT_TYPE' => 'application/json'
        )
      )
    end
  end

  it 'returns the event itself, not a Hash' do
    expect(before_send.call(event, {})).to be(event)
  end

  it 'filters user, extra and query-string data' do
    # Sentry 7 already drops query strings unless send_default_pii is on; set one to check our own scrubbing.
    event.request.query_string = 'pin=1234&locale=en'
    result = before_send.call(event, {})

    expect(result.user).to include(id: 42, mobile: '[FILTERED]')
    expect(result.extra).to include(pin: '[FILTERED]', offer_id: 7)
    expect(result.request.query_string).to include('pin=%5BFILTERED%5D')
    expect(result.request.query_string).to include('locale=en')
  end

  it 'does not ship Rails structured logs to Sentry' do
    expect(Sentry.configuration.rails.structured_logging.enabled).to be(false)
  end
end
