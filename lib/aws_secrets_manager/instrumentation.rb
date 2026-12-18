# frozen_string_literal: true

module AwsSecretsManager
  module Instrumentation
    private

    def report_event(settings, **metadata)
      settings.instrumenter&.call(:fetch, **metadata)
    rescue StandardError => e
      begin
        settings.instrumentation_error&.call(e.class)
      rescue StandardError
        nil
      end
    end
  end
end
