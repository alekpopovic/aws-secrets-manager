# frozen_string_literal: true

module AwsSecretsManager
  # A read submitted to a manager. Inspection never prints a value or exception.
  class Future
    include Redacted

    def initialize(pool, &operation)
      @lock = Monitor.new
      @ready = @lock.new_cond
      @done = false
      @pid = Process.pid
      pool.submit do
        @value = operation.call
      rescue StandardError => error
        @error = error
      ensure
        @lock.synchronize do
          @done = true
          @ready.broadcast
        end
      end
    end

    # A failed read is also ready.
    def ready?
      @lock.synchronize { @done }
    end

    # Wait for the original result. A wait timeout does not cancel the read.
    def value(timeout: nil)
      raise StaleLoadError, "Future belongs to another process" unless @pid == Process.pid
      unless timeout.nil? || Validator.duration?(timeout)
        raise ConfigurationError, "Invalid future timeout"
      end

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout if timeout
      @lock.synchronize do
        until @done
          remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC) if deadline
          raise FetchError, "Async wait timed out" if remaining && !remaining.positive?

          @ready.wait(remaining)
        end
        raise @error if @error

        @value
      end
    end
  end

  # Nonblocking reads using a dedicated, bounded pool per manager.
  module Async
    # @type instance: AwsSecretsManager::Manager

    # Submit one read and return a future without exporting to ENV.
    def fetch_async(name, type: :plaintext, **options)
      settings = snapshot
      definitions = settings.immutable(Validator.call([options.merge(name: name, type: type)]))
      submit_read(settings) { read_many(definitions, settings).first&.last }
    end

    # Submit a configured or explicit group with the same ordering as fetch_all.
    def fetch_all_async(secrets = nil)
      settings = snapshot
      definitions = settings.immutable(Validator.call(secrets || settings.secrets))
      submit_read(settings) { read_all(definitions, settings) }
    end

    private

    def submit_read(settings)
      @lock.synchronize do
        check_revision!(settings)
        if @async_pool && @async_pool.size != settings.concurrency
          @async_pool.close(wait: false)
          @async_pool = nil
        end
        @async_pool ||= WorkerPool.new(settings.concurrency, capacity: 64)
        Future.new(@async_pool) do
          @lock.synchronize { check_revision!(settings) }
          result = yield
          @lock.synchronize { check_revision!(settings) }
          result
        end
      end
    end
  end
end
