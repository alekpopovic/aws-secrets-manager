# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Adapters) do
  it "records OpenTelemetry span events with string keys" do
    span = double("span")
    trace = double("trace", current_span: span)
    expect(span).to(receive(:add_event).with("aws_secrets_manager.fetch", attributes: { "count" => 1 }))
    described_class.opentelemetry(trace).call(:fetch, count: 1)
  end
end
