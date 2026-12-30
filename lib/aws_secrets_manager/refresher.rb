# frozen_string_literal: true

module AwsSecretsManager
  # Track the last successful poll and most recent failure class.
  class RefreshState
    attr_reader :last_at, :error

    # Record success without retaining a response.
    def success
      @last_at = Time.now
      @error = nil
    end

    # Keep only the class of an exception.
    def failure(error)
      @error = error.class
    end
  end

  # Polls for changed values with jitter and bounded exponential backoff.
  class Refresher
    include Redacted

    attr_reader :state

    def initialize(manager, interval:, on_error:, jitter: 0.1, cache_only: false, waiter: nil, &after_reload)
      raise ConfigurationError, "Expected an error handler" unless on_error.respond_to?(:call)

      @state = RefreshState.new
      @waiter = waiter || ->(condition, mutex, delay) { condition.wait(mutex, delay) }
      schedule = RefreshSchedule.new(interval, jitter, random: manager.config.random)
      @mutex = Mutex.new
      @condition = ConditionVariable.new
      @thread = Thread.new do
        while wait(schedule.delay)
          begin
            if cache_only
              manager.preload!(force: true)
              # @type var keys: Array[String]
              keys = []
            else
              keys = manager.reload!
            end
            @state.success
            schedule.reset
            after_reload&.call(keys) unless keys.empty?
          rescue StandardError => error
            @state.failure(error)
            schedule.backoff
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
      handler.call(@state.error)
    rescue StandardError
      nil
    end

    def wait(interval)
      @mutex.synchronize do
        @waiter.call(@condition, @mutex, interval) unless @stopped
        !@stopped
      end
    end
  end

  # Controls a background polling worker owned by one manager.
  module Refresh
    # @type instance: AwsSecretsManager::Manager

    # Poll configured secrets in the background. The block receives changed key names.
    def start_refresh!(**options, &hook)
      if options[:cache_only]
        settings = snapshot
        Validator.call(settings.secrets)
      else
        validate!
      end
      @refresh_lock.synchronize do
        raise ConfigurationError, "Refresh already running" if refresh_running?

        @refresher = Refresher.new(self, interval: options.fetch(:interval), on_error: options.fetch(:on_error), **options.except(:interval, :on_error), &hook)
        @refresh_options = [options, hook]
        true
      end
    end

    # Rebuild process-local resources and resume polling after a fork.
    def after_fork!
      @lock.synchronize do
        @workers = @async_pool = nil
        @circuits = nil
        clear_clients
        @cache = Cache.new
        @loads = Hash.new
        @requests = 0
      end
      restart_refresh! if @refresher && !refresh_running?
    end

    # Restart polling with previously supplied options.
    def restart_refresh!
      options, hook = @refresh_options
      raise ConfigurationError, "No previous refresh settings" unless options

      stop_refresh!
      start_refresh!(interval: options.fetch(:interval), on_error: options.fetch(:on_error), **options.except(:interval, :on_error), &hook)
    end

    # Return true when the poller is alive.
    def refresh_running?
      !!@refresher&.running?
    end

    # Return the time of the last successful reload.
    def last_refresh_at
      @refresher&.state&.last_at
    end

    # Return the last failure class, or nil.
    def last_refresh_error
      @refresher&.state&.error
    end

    # Signal shutdown and wait for any active refresh to finish.
    def stop_refresh!
      worker = @refresh_lock.synchronize { @refresher }
      worker&.stop
      @refresh_lock.synchronize { @refresher = nil if @refresher.equal?(worker) }
    end
  end
end
