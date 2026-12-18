# frozen_string_literal: true

module AwsSecretsManager
  # Reject duplicate keys at any nesting depth, including escaped equivalents.
  class StrictJSON < Hash
    # Called by the JSON parser when constructing objects.
    def []=(key, value)
      raise JSON::ParserError, "Duplicate object key" if key?(key)

      super
    end

    # Use the same parser for secret bodies and typed JSON fields.
    def self.parse(text, max_nesting:)
      JSON.parse(text, object_class: self, max_nesting: max_nesting, allow_duplicate_key: false)
    end
  end
end
