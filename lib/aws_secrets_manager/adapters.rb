# frozen_string_literal: true

module AwsSecretsManager
  # Optional instrumentation callables. The host owns and configures each client.
  module Adapters
    module_function

    # Attach a numeric event to the current OpenTelemetry span.
    def opentelemetry(trace)
      lambda do |event, **data|
        trace.current_span.add_event("aws_secrets_manager.#{event}", attributes: data.transform_keys(&:to_s))
      end
    end

    # Record durations against a histogram with event and success labels.
    def prometheus(histogram)
      lambda do |event, duration:, success:, **|
        histogram.observe(duration, labels: { event: event.to_s, success: success.to_s })
      end
    end

    # Record DogStatsD timings in milliseconds.
    def datadog(statsd)
      lambda do |event, duration:, success:, **|
        statsd.timing("aws_secrets_manager.#{event}", duration * 1000, tags: ["success:#{success}"])
      end
    end

    # Add a Sentry breadcrumb without request identifiers or secret values.
    def sentry(sdk)
      lambda do |event, **data|
        sdk.add_breadcrumb(sdk::Breadcrumb.new(category: "aws_secrets_manager", message: event.to_s, data: data))
      end
    end
  end
end
