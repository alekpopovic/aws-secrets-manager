# frozen_string_literal: true

module AwsSecretsManager
  module Redacted
    def inspect
      "#<#{self.class} [FILTERED]>"
    end
  end
end
