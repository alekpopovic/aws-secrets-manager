# frozen_string_literal: true

module AwsSecretsManager
  class Refresher
    def initialize(interval, on_error, &after_reload)
      unless interval.is_a?(Numeric) && interval.finite? && interval.positive? && on_error.respond_to?(:call)
        raise ConfigurationError, "Expected a positive interval and error handler"
      end

      @mutex = Mutex.new
      @condition = ConditionVariable.new
      @thread = Thread.new do
        while wait(interval)
          begin
            keys = AwsSecretsManager.reload!
          rescue StandardError => e
            on_error.call(e.class)
            next
          end
          after_reload&.call(keys) unless keys.empty?
        end
      end
    end

    def stop
      @mutex.synchronize do
        @stopped = true
        @condition.signal
      end
      @thread.join unless Thread.current == @thread
    end

    private

    def wait(interval)
      @mutex.synchronize do
        @condition.wait(@mutex, interval) unless @stopped
        !@stopped
      end
    end
  end

  class << self
    def start_refresh!(interval:, on_error:, &after_reload)
      validate!
      LOCK.synchronize do
        raise ConfigurationError, "Refresh already running" if @refresher

        @refresher = Refresher.new(interval, on_error, &after_reload)
        true
      end
    end

    def stop_refresh!
      worker = LOCK.synchronize do
        current = @refresher
        @refresher = nil
        current
      end
      worker&.stop
    end
  end
end
