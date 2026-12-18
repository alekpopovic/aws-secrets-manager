# frozen_string_literal: true

module AwsSecretsManager
  # Share one active read between identical callers, retaining no completed results.
  class SingleFlight
    include Redacted

    def initialize
      @lock = Monitor.new
      @pending = Hash.new
    end

    # Detach pending calls on explicit invalidation.
    def invalidate(name)
      @lock.synchronize { @pending.delete_if { |keys, _| keys.any? { |key| key[:name] == name } } }
    end

    # Waiters receive the leader's result or error.
    def call(keys, timeout)
      leader = false
      state = @lock.synchronize do
        @pending[keys] ||= begin
          leader = true
          { owner: Thread.current, ready: @lock.new_cond }
        end
      end
      unless leader
        return @lock.synchronize do
          raise ConfigurationError, "Recursive read" if state[:owner] == Thread.current

          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
          until state[:done]
            remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
            raise FetchError, "Read wait timed out" unless remaining.positive?

            state[:ready].wait(remaining)
          end
          raise state[:error] if state[:error]

          state.fetch(:value)
        end
      end
      state[:value] = yield
    rescue StandardError => error
      state[:error] = error if leader
      raise
    ensure
      if leader
        @lock.synchronize do
          @pending.delete(keys) if @pending[keys].equal?(state)
          state[:done] = true
          state[:ready].broadcast
        end
      end
    end
  end
end
