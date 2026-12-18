# frozen_string_literal: true

module AwsSecretsManager
  # Reports timing and counts without names or values.
  module Instrumentation
    class << self
      # Dispatch a numeric event to a configured metrics adapter.
      def emit(settings, event, count: 1, success: true, duration: 0.0)
        settings.instrumenter&.call(event, count: count, success: success, duration: duration)
      rescue StandardError => error
        begin
          settings.instrumentation_error&.call(error.class)
        rescue StandardError
          nil
        end
      end
    end

    private

    def measure(settings, event, count)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      success = false
      result = yield
      success = true
      result
    ensure
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      Instrumentation.emit(settings, event, count: count, success: success, duration: elapsed)
    end
  end
end
