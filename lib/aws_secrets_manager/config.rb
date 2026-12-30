# frozen_string_literal: true

module AwsSecretsManager
  # Configures the default API and isolated manager instances.
  module Config
    # @type instance: AwsSecretsManager::Manager

    PLAINTEXT = "plaintext"
    KEY_VALUE = "key_value"

    # Holds read options, credentials providers and secret definitions.
    class Configuration
      include Redacted
      include ConfigurationValidator

      # Supported manager keyword options.
      OPTIONS = %i[shared_cache operation_timeout circuit_cooldown circuit_threshold failover_regions regional_credentials reuse_workers coalesce clock random ttl_jitter negative_cache_ttl cache_max_bytes env_enabled max_secret_size max_json_depth max_env_keys strict require_prefix require_allowlist secret_prefix stale_if_error cache_wait_timeout concurrency cache_size on_missing protected_keys region client client_options cache_ttl instrumentation_error instrumenter batch overwrite on_conflict prefix].freeze
      attr_reader :secrets, :revision, :source_revision

      OPTIONS.each do |field|
        attr_reader field

        define_method("#{field}=") do |value|
          # @type self: AwsSecretsManager::Config::Configuration
          @lock.synchronize do
            if (field == :client && !client.equal?(value)) || ([:client_options, :regional_credentials].include?(field) && public_send(field) != value)
              @source_revision = Object.new
              @shared_cache = nil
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
        @env_enabled = true
        @shared_cache = nil
        @cache_max_bytes = nil
        @negative_cache_ttl = 0
        @ttl_jitter = 0
        @random = -> { rand }
        @clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
        @coalesce = false
        @reuse_workers = false
        @regional_credentials = Hash.new.freeze
        @failover_regions = Hash.new.freeze
        @circuit_threshold = 0
        @circuit_cooldown = 30
        @operation_timeout = nil
        @client_options = Hash.new.freeze
        @secrets = Array.new.freeze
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

      # Register an SDK refreshing role provider for a region.
      def assume_role(role_arn:, session_name:, region: self.region, **options)
        raise ConfigurationError, "Expected a region" unless Validator.region?(region)

        provider = Aws::AssumeRoleCredentials.new(role_arn: role_arn, role_session_name: session_name, region: region, **options)
        self.regional_credentials = regional_credentials.merge(region => provider)
      rescue Aws::STS::Errors::ServiceError, Seahorse::Client::NetworkingError
        raise CredentialsError, "Unable to assume role", cause: nil
      end

      def secret(name, type: :plaintext, **options)
        @lock.synchronize do
          if block_given?
            schema = Schema.new(self)
            yield schema
            options[:schema] = schema.seal
          end
          entry = immutable(options.merge(name: name, type: type))
          return if @secrets.include?(entry)

          @secrets = (@secrets + [entry]).freeze
          @revision = Object.new
        end
      end

      def load_yaml(path, environment: nil)
        data = YamlLoader.read(path)
        data = data.fetch(environment.to_s) if environment && data.is_a?(Hash)
        unless data.is_a?(Hash) && (data.keys - %w[region prefix secrets]).empty?
          raise ConfigurationError, "Expected region, prefix and secrets"
        end

        definitions = Validator.call(data.fetch("secrets"))
        selected_region = data.fetch("region", region)
        selected_prefix = data.fetch("prefix", prefix)
        unless (selected_region.nil? || Validator.region?(selected_region)) && selected_prefix.is_a?(String)
          raise ConfigurationError, "Invalid YAML options"
        end
        @lock.synchronize do
          self.region = selected_region
          self.prefix = selected_prefix
          @secrets = immutable(definitions)
        end
      rescue KeyError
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
        @async_pool&.close(wait: false)
        @async_pool = nil
        @workers&.close(wait: false)
        @workers = nil
        @snapshot = nil
        @config = candidate
        @loads = Hash.new
        @cache = Cache.new
        @requests = 0
        clear_clients
      end
    end

    # Stop workers and discard cached data. The manager can be configured again.
    def close
      reset!
      true
    end

    # Stop polling and clear configuration and cache without deleting ENV values.
    def reset!
      stop_refresh!
      @refresh_options = nil
      pools = @lock.synchronize do
        previous = [@async_pool, @workers].compact
        @async_pool = @workers = nil
        @snapshot = nil
        @circuits = nil
        @config = Configuration.new(@lock)
        @loads = Hash.new
        @owned = Hash.new
        @cache = Cache.new
        @requests = 0
        clear_clients
        previous
      end
      pools.each(&:close)
    end
  end
end
