# frozen_string_literal: true

require "timeout"

RSpec.describe(AwsSecretsManager, "refresh worker") do
  include_context "stubbed AWS"

  it "continues after a failed poll and reports successful reloads" do
    events = Queue.new
    described_class.config.secret("rotating")
    client.stub_responses(:get_secret_value, "AccessDeniedException", { secret_string: "new" })
    described_class.start_refresh!(interval: 0.01, on_error: ->(error) { events << error }) { |keys| events << keys }
    Timeout.timeout(3) do
      expect(events.pop).to(eq(AwsSecretsManager::AccessDeniedError))
      expect(events.pop).to(eq(["ROTATING"]))
    end
    expect(ENV["ROTATING"]).to(eq("new"))
  ensure
    described_class.stop_refresh!
  end

  it "rejects zero intervals" do
    described_class.config.secret("example")
    expect { described_class.start_refresh!(interval: 0, on_error: proc {}) }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end

RSpec.describe(AwsSecretsManager, "worker lifecycle") do
  include_context "stubbed AWS"

  it "survives failing callbacks and supports restart" do
    events = Queue.new
    described_class.config.secret("worker")
    client.stub_responses(:get_secret_value, secret_string: "ok")
    described_class.start_refresh!(interval: 0.02, on_error: ->(e) {
                                                               events << e
                                                               raise "handler" }) { raise "hook" }
    Timeout.timeout(3) { expect(events.pop).to(eq(RuntimeError)) }
    expect(described_class.last_refresh_at).to(be_a(Time))
    expect(described_class.refresh_running?).to(be(true))
    expect { described_class.start_refresh!(interval: 1, on_error: proc {}) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    described_class.restart_refresh!
    described_class.stop_refresh!
    expect(described_class.refresh_running?).to(be(false))
  end
end
