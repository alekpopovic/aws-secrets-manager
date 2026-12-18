# frozen_string_literal: true

module AwsSecretsManager
  # Prevents inspect from rendering secrets held by internal objects.
  module Redacted
    # Return a filtered object description.
    def inspect
      "#<#{self.class} [FILTERED]>"
    end
  end
end
