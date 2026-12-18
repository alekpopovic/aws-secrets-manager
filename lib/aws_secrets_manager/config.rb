# frozen_string_literal: true

module AwsSecretsManager
  # Configures the default API and isolated manager instances.
  module Config
    PLAINTEXT = "plaintext"
    KEY_VALUE = "key_value"

    # Holds read options, credentials providers and secret definitions.
    class Configuration
      include Redacted

      # Supported manager keyword options.
      OPTIONS = %i[max_secret_size max_json_depth max_env_keys strict require_prefix require_allowlist secret_prefix stale_if_error cache_wait_timeout concurrency cache_size on_missing protected_keys region client client_options cache_ttl instrumentation_error instrumenter batch overwrite on_conflict prefix].freeze
      attr_reader :secrets, :revision, :source_revision

      OPTIONS.each do |field|
        attr_reader field

        define_method("#{field}=") do |value|
          @lock.synchronize do
            if (field == :client && !client.equal?(value)) || (field == :client_options && client_options != value)
              @source_revision = Object.new
            end
            instance_variable_set("@#{field}", immutable(value))
            @revision = Object.new
          end
        end
      end

      # Copy and freeze caller-owned data structures without freezing SDK clients.
      def immutable(value)
        case value
        when Hash then value.transform_values { |entry| immutable(entry) }.freeze
        when Array then value.map { |entry| immutable(entry) }.freeze
        when String then value.dup.freeze
        else value
        end
      end

      alias_method :aws_region, :region
      alias_method :aws_region=, :region=

      def initialize(lock = Monitor.new)
        @lock = lock
        @revision = Object.new
        @source_revision = Object.new
        @client_options = {}.freeze
        @secrets = [].freeze
        @overwrite = false
        @strict = @require_prefix = @require_allowlist = false
        @batch = false
        @cache_ttl = 0
        @stale_if_error = 0
        @cache_size = 128
        @max_secret_size = 65_536
        @max_json_depth = 100
        @max_env_keys = 1000
        @cache_wait_timeout = 30
        @concurrency = 1
        @on_conflict = :raise
        @on_missing = :keep
        @prefix = ""
        @secret_prefix = ""
        @protected_keys = %w[PATH HOME RUBYOPT RUBYLIB LD_PRELOAD BUNDLE_GEMFILE BUNDLE_PATH GEM_HOME GEM_PATH LD_LIBRARY_PATH DYLD_INSERT_LIBRARIES AWS_PROFILE AWS_CONFIG_FILE AWS_SHARED_CREDENTIALS_FILE AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN].freeze
      end

      def secret(name, type: :plaintext, **options)
        @lock.synchronize do
          entry = immutable(options.merge(name: name, type: type))
          return if @secrets.include?(entry)

          @secrets = (@secrets + [entry]).freeze
          @revision = Object.new
        end
      end

      def load_yaml(path, environment: nil)
        require "yaml"

        data = YAML.safe_load(File.read(path), aliases: false)
        data = data.fetch(environment.to_s) if environment && data.is_a?(Hash)
        unless data.is_a?(Hash) && (data.keys - %w[region prefix secrets]).empty?
          raise ConfigurationError, "Expected region, prefix and secrets"
        end

        definitions = Validator.call(data.fetch("secrets"))
        selected_region = data.fetch("region", region)
        selected_prefix = data.fetch("prefix", prefix)
        unless (selected_region.nil? || Validator.string?(selected_region)) && selected_prefix.is_a?(String)
          raise ConfigurationError, "Invalid YAML options"
        end
        @lock.synchronize do
          self.region = selected_region
          self.prefix = selected_prefix
          @secrets = immutable(definitions)
        end
      rescue Psych::Exception, KeyError, SystemCallError
        raise ConfigurationError, "Cannot load YAML configuration", cause: nil
      end

      # Resolve an AWS identifier without altering a full ARN.
      def identifier(name)
        identifier = if secret_prefix.empty? || name.start_with?("arn:")
          name
        else
          [secret_prefix.delete_suffix("/"), name.delete_prefix("/")].join("/")
        end
        Validator.validate_identity!("name" => identifier)
        identifier
      end

      def validate!
        unless [max_secret_size, max_json_depth, max_env_keys].all? { |limit| limit.is_a?(Integer) && limit.positive? } && max_json_depth <= 100
          raise ConfigurationError, "Invalid input limits"
        end
        unless [strict, require_prefix, require_allowlist].all? { |flag| [true, false].include?(flag) }
          raise ConfigurationError, "Invalid ENV policy"
        end
        raise ConfigurationError, "Invalid secret prefix" unless secret_prefix.is_a?(String)
        raise ConfigurationError, "Invalid stale window" unless Validator.duration?(stale_if_error)
        raise ConfigurationError, "Invalid cache wait timeout" unless Validator.duration?(cache_wait_timeout)
        unless (region.nil? || Validator.region?(region)) && (client.nil? || client.respond_to?(:get_secret_value)) &&
            client_options.is_a?(Hash) && client_options.keys.all?(Symbol) &&
            (!client_options.key?(:region) || Validator.region?(client_options[:region])) &&
            (instrumentation_error.nil? || instrumentation_error.respond_to?(:call))
          raise ConfigurationError, "Invalid AWS settings or telemetry callback"
        end

        unless concurrency.is_a?(Integer) && concurrency.between?(1, 32)
          raise ConfigurationError, "Expected concurrency between 1 and 32"
        end

        raise ConfigurationError, "Invalid cache size" unless cache_size.is_a?(Integer) && cache_size.positive?
        raise ConfigurationError, "Unknown missing key policy" unless [:keep, :remove, :raise].include?(on_missing)

        unless protected_keys.is_a?(Array) && protected_keys.all? { |key| Validator.string?(key) }
          raise ConfigurationError, "Invalid protected keys"
        end

        unless Validator.duration?(cache_ttl) && [true, false].include?(batch) &&
            (instrumenter.nil? || instrumenter.respond_to?(:call))
          raise ConfigurationError, "Invalid read options"
        end

        unless [true, false].include?(overwrite) && [:raise, :skip].include?(on_conflict) &&
            prefix.is_a?(String) && client_options.is_a?(Hash)
          raise ConfigurationError, "Invalid environment or SDK configuration"
        end
      end
    end

    # Return this manager’s configuration.
    def config
      @lock.synchronize { @config ||= Configuration.new(@lock) }
    end

    # Apply a configuration block. Exceptions discard the proposed changes.
    def configure
      @lock.synchronize do
        candidate = config.dup
        yield candidate
        return if candidate.revision.equal?(config.revision)
        candidate.validate!
        Validator.call(candidate.secrets) unless candidate.secrets.empty?
        @config = candidate
        @loads = {}
        @cache = Cache.new
        @requests = 0
        clear_clients
      end
    end

    # Stop polling and clear configuration and cache without deleting ENV values.
    def reset!
      stop_refresh!
      @refresh_options = nil
      @lock.synchronize do
        @config = Configuration.new(@lock)
        @loads = {}
        @owned = {}
        @cache = Cache.new
        @requests = 0
        clear_clients
      end
    end
  end
end
