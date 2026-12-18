# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Adapters) do
  it "records OpenTelemetry span events with string keys" do
    span = double("span")
    trace = double("trace", current_span: span)
    expect(span).to(receive(:add_event).with("aws_secrets_manager.fetch", attributes: { "count" => 1 }))
    described_class.opentelemetry(trace).call(:fetch, count: 1)
  end
end

RSpec.describe(AwsSecretsManager::Adapters, "Prometheus") do
  it "exports seconds with bounded labels" do
    sink = double("histogram")
    expect(sink).to(receive(:observe).with(0.1, labels: { event: "fetch", success: "true" }))
    described_class.prometheus(sink).call(:fetch, duration: 0.1, success: true)
  end
end

RSpec.describe(AwsSecretsManager::Adapters, "Datadog") do
  it "converts seconds to milliseconds" do
    sink = double("statsd")
    expect(sink).to(receive(:timing).with("aws_secrets_manager.fetch", 100.0, tags: ["success:false"]))
    described_class.datadog(sink).call(:fetch, duration: 0.1, success: false)
  end
end

RSpec.describe(AwsSecretsManager::Adapters, "Sentry") do
  it "records only the supplied event metadata" do
    sdk = Module.new
    sdk.const_set(:Breadcrumb, Struct.new(:category, :message, :data, keyword_init: true))
    expect(sdk).to(receive(:add_breadcrumb).with(having_attributes(message: "load", data: { count: 2 })))
    described_class.sentry(sdk).call(:load, count: 2)
  end
end
