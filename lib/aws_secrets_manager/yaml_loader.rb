# frozen_string_literal: true

module AwsSecretsManager
  # Parse one bounded YAML document without aliases, custom objects or repeated keys.
  module YamlLoader
    # Maximum configuration file size in bytes.
    LIMIT = 1_048_576

    class << self
      # Read at most one byte beyond the allowed size.
      def read(path)
        require "yaml"

        data = File.binread(path, LIMIT + 1)
        raise ConfigurationError, "YAML file too large" if data.bytesize > LIMIT

        stream = YAML.parse_stream(data)
        raise ConfigurationError, "Expected one YAML document" unless stream.children.one?

        check(stream, 0)
        YAML.safe_load(data, aliases: false)
      rescue Psych::Exception, SystemCallError, ArgumentError
        raise ConfigurationError, "Cannot load YAML configuration", cause: nil
      end

      # Check mappings before Psych converts them to hashes.
      def check(node, depth)
        raise ConfigurationError, "YAML nesting limit" if depth > 64

        if node.mapping?
          # @type var seen: Hash[String, bool]
          seen = {}
          node.children.each_slice(2) do |key, _|
            raise ConfigurationError, "Invalid or repeated YAML key" unless key.scalar? && !seen.key?(key.value)

            seen[key.value] = true
          end
        end
        node.children&.each { |child| check(child, depth + 1) }
      end
    end
  end
end
