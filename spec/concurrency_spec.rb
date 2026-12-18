# frozen_string_literal: true

require "timeout"

RSpec.describe(AwsSecretsManager, "concurrent calls") do
  include_context "stubbed AWS"

  it "discards an older response after reset and another load" do
    started = Queue.new
    release = Queue.new
    client.stub_responses(:get_secret_value, lambda do |_|
      started << true
      release.pop
      { secret_string: "old" }
    end, { secret_string: "new" })
    task = Thread.new do
      described_class.load!("race")
    rescue AwsSecretsManager::StaleLoadError
      :stale
    end
    Timeout.timeout(3) { started.pop }
    described_class.reset!
    described_class.load!("race")
    release << true
    expect(task.value).to(eq(:stale))
    expect(ENV["RACE"]).to(eq("new"))
  ensure
    release << true
    task&.join
  end
end
