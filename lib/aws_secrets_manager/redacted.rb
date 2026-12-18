# frozen_string_literal: true

module AwsSecretsManager
  # Prevents inspect from rendering secrets held by internal objects.
  module Redacted
    # Return a filtered object description.
    def pretty_print(printer)
      printer.text(inspect)
    end

    # Hide nested state in console output.
    def inspect
      "#<#{self.class} [FILTERED]>"
    end
  end
end
