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

RSpec.describe(AwsSecretsManager::Manager, "after fork") do
  it "rebuilds SDK clients and resumes polling in the child" do
    skip unless Process.respond_to?(:fork)

    manager = described_class.new(client_options: { stub_responses: true, region: "eu-west-1" })
    manager.config.secret("fork")
    old = manager.client
    manager.start_refresh!(interval: 60, on_error: proc {})
    pid = fork do
      manager.after_fork!
      ok = manager.refresh_running? && manager.client != old
      manager.stop_refresh!
      exit!(ok)
    end
    expect(Process.wait2(pid).last).to(be_success)
    expect(manager.refresh_running?).to(be(true))
  ensure
    manager&.stop_refresh!
  end

  it "keeps polling without hooks when values do not change" do
    manager = described_class.new(region: "eu-west-1", client_options: { stub_responses: true })
    manager.config.secret("poll")
    manager.client.stub_responses(:get_secret_value, secret_string: "ok")
    manager.start_refresh!(interval: 0.01, on_error: proc {})
    Timeout.timeout(3) { sleep(0.01) until manager.stats[:aws_requests] >= 3 }
    expect(manager.last_refresh_error).to(be_nil)
  ensure
    manager.stop_refresh!
  end
end

RSpec.describe(AwsSecretsManager::RefreshSchedule) do
  it "caps repeated failures and resets after success" do
    schedule = described_class.new(1, 0)
    8.times { schedule.backoff }
    expect(schedule.delay).to(eq(16))
    schedule.reset
    expect(schedule.delay).to(eq(1))
    expect(described_class.new(2, 0.5).delay).to(be_between(2, 3))
  end
end
