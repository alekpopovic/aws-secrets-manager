# frozen_string_literal: true

module AwsSecretsManager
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
