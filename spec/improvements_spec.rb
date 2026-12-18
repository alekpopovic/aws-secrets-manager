# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "release regressions") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "keeps a stopped worker stopped after a fork but permits explicit restart" do
    manager.config.secret("demo")
    manager.start_refresh!(interval: 60, on_error: ->(*) {})
    manager.stop_refresh!
    manager.after_fork!
    expect(manager.refresh_running?).to(be(false))
    expect(manager.restart_refresh!).to(be(true))
  ensure
    manager.stop_refresh!
  end
end
