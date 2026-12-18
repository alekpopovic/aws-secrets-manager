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
  end
end
