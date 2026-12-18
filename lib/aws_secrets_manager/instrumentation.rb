# frozen_string_literal: true

module AwsSecretsManager
  # Reports timing and counts without names or values.
  module Instrumentation
    private

    def report_event(settings, **metadata)
      settings.instrumenter&.call(:fetch, **metadata)
    rescue StandardError => error
      begin
        settings.instrumentation_error&.call(error.class)
      rescue StandardError
        nil
      end
    end
  end
end
