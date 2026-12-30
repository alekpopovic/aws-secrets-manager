# frozen_string_literal: true

module AwsSecretsManager
  # Per-region breaker. All transitions run under the manager monitor.
  class Circuit
    def initialize
      @generation = Object.new
      @failures = 0
      @retry_at = nil
      @probing = false
    end

    # Report cooldown and recovery without starting a probe.
    def status(now)
      return :closed unless @retry_at

      now < @retry_at ? :open : :half_open
    end

    # Admit a single probe after the cooldown.
    def admit(now)
      raise TransientError, "Regional circuit open" if @probing || status(now) == :open

      @probing = !@retry_at.nil?
      @generation
    end

    # Ignore late completions from before an open or reset transition.
    def finish(generation, settings, transient)
      return unless generation.equal?(@generation)

      @probing = false
      @failures = transient ? @failures + 1 : 0
      if @failures >= settings.circuit_threshold
        @generation = Object.new
        @retry_at = settings.clock.call + settings.circuit_cooldown
      else
        @retry_at = nil
      end
    end
  end

  # Bound an entire group of SDK reads, including regional retries.
  module ReadPolicy
    # @type instance: AwsSecretsManager::Manager

    # Read the local breaker state without an SDK request.
    def circuit_status(region: config.region)
      settings = snapshot
      return :disabled if settings.circuit_threshold.zero?

      @lock.synchronize { circuits(settings)[region]&.status(settings.clock.call) || :closed }
    end

    # Allow the next regional request immediately.
    def reset_circuit!(region: config.region)
      settings = snapshot
      @lock.synchronize { circuits(settings).delete(region) }
      true
    end

    private

    def circuits(settings)
      check_revision!(settings)
      @circuits = nil unless @circuit_revision.equal?(settings.revision)
      @circuit_revision = settings.revision
      @circuits ||= Hash.new
    end

    def regional_read(items, settings, deadline, &operation)
      region = items.first[:region]
      attempt(region, settings, deadline, &operation)
    rescue TransientError
      fallback = settings.failover_regions[region]
      raise unless fallback && items.none? { |item| item[:name].start_with?("arn:") }

      Instrumentation.emit(settings, :failover)
      attempt(fallback, settings, deadline, &operation)
    end

    def attempt(region, settings, deadline)
      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC) if deadline
      raise TransientError, "Operation timed out" if remaining && !remaining.positive?

      if settings.circuit_threshold.positive?
        breaker, generation = @lock.synchronize do
          current = circuits(settings)[region] ||= Circuit.new
          [current, current.admit(settings.clock.call)]
        end
      end
      transient = false
      begin
        Timeout.timeout(remaining) { yield Fetcher.new(connection(region, settings), settings) }
      rescue Timeout::Error, TransientError
        transient = true
        raise TransientError, "Temporary AWS failure", cause: nil
      ensure
        @lock.synchronize { breaker.finish(generation, settings, transient) } if breaker
      end
    end
  end
end
