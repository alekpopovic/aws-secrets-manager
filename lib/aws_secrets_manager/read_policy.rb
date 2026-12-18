# frozen_string_literal: true

module AwsSecretsManager
  # Bound an entire group of SDK reads, including regional retries.
  module ReadPolicy
    # @type instance: AwsSecretsManager::Manager

    private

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
      circuit = settings.circuit_threshold.positive?
      if circuit
        # @type var state: untyped
        state = nil
        @lock.synchronize do
          check_revision!(settings)
          @circuits = Hash.new unless @circuit_revision.equal?(settings.revision)
          @circuit_revision = settings.revision
          state = @circuits[region] ||= [0, nil]
          raise TransientError, "Regional circuit open" if state.last && settings.clock.call < state.last
        end
      end
      begin
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC) if deadline
        raise TransientError, "Operation timed out" if remaining && !remaining.positive?

        value = Timeout.timeout(remaining) { yield Fetcher.new(connection(region, settings), settings) }
        @lock.synchronize { state.replace([0, nil]) } if circuit
        value
      rescue Timeout::Error, TransientError
        if circuit
          @lock.synchronize do
            state[0] += 1
            state[1] = settings.clock.call + settings.circuit_cooldown if state.first >= settings.circuit_threshold
          end
        end
        raise TransientError, "Temporary AWS failure", cause: nil
      end
    end
  end
end
