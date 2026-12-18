# frozen_string_literal: true

module AwsSecretsManager
  # Polls for changed values with jitter and bounded exponential backoff.
  class Refresher
    include Redacted

    attr_reader :last_at, :error

    def initialize(manager, interval:, on_error:, jitter: 0.1, &after_reload)
      unless Validator.duration?(interval) && interval.positive? &&
          on_error.respond_to?(:call) && Validator.duration?(jitter) && jitter <= 0.5
        raise ConfigurationError, "Invalid refresh settings"
      end

      @mutex = Mutex.new
      @condition = ConditionVariable.new
      @thread = Thread.new do
        delay = interval
        while wait(delay * (1 + jitter * rand))
          begin
            keys = manager.reload!
            @last_at = Time.now
            @error = nil
            delay = interval
            after_reload&.call(keys) unless keys.empty?
          rescue StandardError => error
            @error = error.class
            delay = [delay * 2, interval * 16].min
            Instrumentation.emit(manager.config, :refresh_error, success: false)
            notify(on_error)
          end
        end
      end
    end

    def running?
      @thread.alive?
    end

    # Wake a sleeping worker and wait for an active read to finish.
    def stop
      @mutex.synchronize do
        @stopped = true
        @condition.signal
      end
      @thread.join unless Thread.current == @thread
    end

    private

    def notify(handler)
      handler.call(@error)
    rescue StandardError
      nil
    end

    def wait(interval)
      @mutex.synchronize do
        @condition.wait(@mutex, interval) unless @stopped
        !@stopped
      end
    end
  end

  # Controls a background polling worker owned by one manager.
  module Refresh
    # Poll configured secrets in the background. The block receives changed key names.
    def start_refresh!(**options, &hook)
      validate!
      @refresh_lock.synchronize do
        raise ConfigurationError, "Refresh already running" if refresh_running?

        @refresher = Refresher.new(self, **options, &hook)
        @refresh_options = [options, hook]
        true
      end
    end

    # Rebuild process-local resources and resume polling after a fork.
    def after_fork!
      LOCK.synchronize do
        clear_clients
        clear_cache!
        @loads = {}
        @requests = 0
      end
      restart_refresh! if @refresh_options && !refresh_running?
    end

    # Restart polling with previously supplied options.
    def restart_refresh!
      options, hook = @refresh_options
      raise ConfigurationError, "No previous refresh settings" unless options

      stop_refresh!
      start_refresh!(**options, &hook)
    end

    # Return true when the poller is alive.
    def refresh_running?
      !!@refresher&.running?
    end

    # Return the time of the last successful reload.
    def last_refresh_at
      @refresher&.last_at
    end

    # Return the last failure class, or nil.
    def last_refresh_error
      @refresher&.error
    end

    # Signal shutdown and wait for any active refresh to finish.
    def stop_refresh!
      worker = @refresh_lock.synchronize { @refresher }
      worker&.stop
      @refresh_lock.synchronize { @refresher = nil if @refresher.equal?(worker) }
    end
  end
end
