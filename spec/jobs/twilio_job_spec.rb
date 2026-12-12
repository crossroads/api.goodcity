require "rails_helper"

describe TwilioJob, :type => :job do

  let(:options) { { to: generate(:mobile), body: "This is a test", from: generate(:mobile), risk_check: "disable" } }
  let(:twilio_client) { double(:twilio_client) }
  let(:system_phone_number) { '1234567890' }

  context "send_to_twilio?" do
    it "returns false if no 'to' number" do
      job = TwilioJob.new
      expect(job.send(:send_to_twilio?, { to: nil, body: "test" })).to be_falsey
    end
    it "returns false if not production environment" do
      job = TwilioJob.new
      allow(Rails.env).to receive(:production?).and_return(false)
      expect(job.send(:send_to_twilio?, { to: generate(:mobile), body: "test" })).to be_falsey
    end
    it "returns false if 'to' number is our own Twilio number" do
      job = TwilioJob.new
      allow(Rails.env).to receive(:production?).and_return(true)
      allow(Rails.configuration.x.secrets).to receive(:twilio).and_return({ phone_number: system_phone_number })
      expect(job.send(:send_to_twilio?, { to: "+#{system_phone_number}", body: "test" })).to be_falsey
    end
    it "returns true if 'to' number is present, in production, and not our own number" do
      job = TwilioJob.new
      allow(Rails.env).to receive(:production?).and_return(true)
      allow(Rails.configuration.x.secrets).to receive(:twilio).and_return({ phone_number: system_phone_number })
      expect(job.send(:send_to_twilio?, { to: "+#{system_phone_number.reverse}", body: "test" })).to be_truthy
    end
  end

  context "twilio_from" do
    it "returns phone number with '+' prefix if not present" do
      job = TwilioJob.new
      allow(Rails.configuration.x.secrets).to receive(:twilio).and_return({ phone_number: '1234567890' })
      expect(job.send(:twilio_from)).to eq('+1234567890')
    end
    it "returns phone number with '+' prefix if is already present" do
      job = TwilioJob.new
      allow(Rails.configuration.x.secrets).to receive(:twilio).and_return({ phone_number: '+1234567890' })
      expect(job.send(:twilio_from)).to eq('+1234567890')
    end
  end

  context "production environment" do
    before do
      allow(Twilio::REST::Client).to receive(:new).and_return(twilio_client)
      allow_any_instance_of(TwilioJob).to receive(:send_to_twilio?).and_return(true)
    end
  
    it "should call twilio SDK with options" do
      # prevent Twilio from sending an actual SMS
      expect(twilio_client).to receive_message_chain(:messages, :create).with(options)
      TwilioJob.new.perform(options)
    end
  end

  # The test above uses a plain double, which accepts any arguments. This one drives the
  # real twilio-ruby client, whose MessageList#create takes keyword arguments only, so it
  # catches a positional hash being passed (Ruby 3 no longer converts it to keywords).
  context "production environment, real Twilio client" do
    let(:account_sid) { "AC00000000000000000000000000000000" }
    let(:job_options) { { to: "+85261111111", body: "Single-use pin is 1234." } }
    let(:messages_url) { "https://api.twilio.com/2010-04-01/Accounts/#{account_sid}/Messages.json" }

    before do
      allow(Rails.configuration.x.secrets).to receive(:twilio).and_return(
        account_sid: account_sid, auth_token: "token", phone_number: "+85230000000"
      )
      allow_any_instance_of(TwilioJob).to receive(:send_to_twilio?).and_return(true)
      stub_request(:post, messages_url).to_return(
        status: 201, headers: { "Content-Type" => "application/json" },
        body: { sid: "SM00000000000000000000000000000000", account_sid: account_sid, status: "queued" }.to_json
      )
    end

    it "posts the SMS to Twilio with from, to, body and risk check" do
      TwilioJob.new.perform(job_options)
      expect(WebMock).to have_requested(:post, messages_url).with(body: {
        "From" => "+85230000000", "To" => "+85261111111",
        "Body" => "Single-use pin is 1234.", "RiskCheck" => "disable"
      })
    end

    it "works with the arguments as ActiveJob deserializes them" do
      TwilioJob.perform_now(*ActiveJob::Arguments.deserialize(ActiveJob::Arguments.serialize([job_options])))
      expect(WebMock).to have_requested(:post, messages_url)
    end
  end

  context "staging environment" do
    before do
      allow(Rails.env).to receive(:staging?).and_return(true)
      allow_any_instance_of(TwilioJob).to receive(:send_to_twilio?).and_return(false)
    end

    it "should send an email instead of an SMS" do
      expect(ActionMailer::Base).to receive(:mail).with(
        from: ENV['EMAIL_FROM'],
        to: ENV['EMAIL_FROM'],
        subject: "SMS to #{options[:to]}",
        body: options[:body]
      ).and_return(double(deliver: true))

      TwilioJob.new.perform(options)
    end
  end
end
