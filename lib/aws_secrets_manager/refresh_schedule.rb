# frozen_string_literal: true

module AwsSecretsManager
  # Keep retry policy independent of thread and callback lifetimes.
  class RefreshSchedule
    def initialize(interval, jitter, random: -> { rand })
      unless Validator.duration?(interval) && interval.positive? && Validator.duration?(jitter) && jitter <= 0.5
        raise ConfigurationError, "Invalid refresh settings"
      end

      @random = random
      @interval = interval
      @jitter = jitter
      reset
    end

    # Next poll time in seconds, including positive jitter.
    def delay
      @delay * (1 + @jitter * @random.call)
    end

    # Restore the configured interval after a successful reload.
    def reset
      @delay = @interval
    end

    # Double the delay up to sixteen times the base interval.
    def backoff
      @delay = [@delay * 2, @interval * 16].min
    end
  end
end
