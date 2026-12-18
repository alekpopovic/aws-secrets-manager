# frozen_string_literal: true

module AwsSecretsManager
  # Dispatch CLI operations with explicit output projections.
  class Commands
    include Redacted

    # Commands independent of a pre-existing configuration.
    OFFLINE = %w[version init schema completion].freeze
    # Help text for every public subcommand.
    HELP = {
      "validate" => "Validate without AWS access", "doctor" => "Check required metadata",
      "list" => "List configured identifiers", "plan" => "Preview ENV actions",
      "version" => "Print the gem version", "exec" => "Load ENV and run -- command args",
      "init" => "Create a starter file without overwriting", "schema" => "Print the configuration JSON Schema",
      "completion" => "Print completions for bash, zsh or fish",
      "check" => "Read and validate configured exports", "diff" => "List changed ENV names",
      "describe" => "Print selected metadata for configured secrets", "versions" => "Print configured version history",
    }.freeze

    def initialize(manager)
      @manager = manager
    end

    # Return only safe command fields.
    def call(command, path, args, json)
      case command
      when "version" then VERSION
      when "validate" then "Configuration valid"
      when "list"
        definitions = @manager.config.secrets.map { |item| item.slice(:type, :name) }
        json ? definitions : definitions.map { |item| "#{item[:type]} #{item[:name].dump}" }.join("\n")
      when "doctor"
        @manager.config.secrets.each do |item|
          present = @manager.exists?(item[:name], region: item.fetch(:region, @manager.config.region))
          raise SecretNotFoundError unless present || item[:optional]
        end
        "Required secrets available"
      when "plan" then @manager.plan
      when "diff" then @manager.plan.except(:skip)
      when "check"
        raise EnvConflictError unless @manager.plan[:conflicts].empty?

        "Required secrets valid"
      when "describe", "versions" then MetadataCommand.new(@manager).call(command)
      else SetupCommand.new.call(command, path, args)
      end
    end
  end

  # Project only metadata needed for rotation diagnostics.
  class MetadataCommand
    include Redacted

    def initialize(manager)
      @manager = manager
    end

    # Avoid free-form descriptions, KMS configuration and tags.
    def call(command)
      @manager.config.secrets.map do |item|
        name = item.fetch(:name)
        region = item.fetch(:region, @manager.config.region)
        if command == "describe"
          { name: name, rotation: @manager.rotation_status(name, region: region) }
        else
          { name: name, versions: @manager.versions(name, region: region).map { |version| version.slice(:version_id, :version_stages, :created_date) } }
        end
      end
    end
  end

  # Local initialization, completion and machine-readable configuration format.
  class SetupCommand
    # Produce an offline result.
    def call(command, path, args)
      case command
      when "init"
        require "fileutils"
        FileUtils.mkdir_p(File.dirname(path))
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          file.puts("prefix: APP_", "secrets:", "  - name: replace-me", "    type: plaintext")
        end
        "Configuration created"
      when "schema" then schema
      when "completion"
        raise ValidationError unless args.one?

        commands = Commands::HELP.keys.join(" ")
        case args.first
        when "bash" then "complete -W '#{commands}' aws-secrets-manager"
        when "zsh" then "compdef '_values command #{commands}' aws-secrets-manager"
        when "fish" then "complete -c aws-secrets-manager -f -a '#{commands}'"
        else raise ValidationError
        end
      end
    end

    private

    def schema
      string = { type: "string", minLength: 1 }
      # @type var properties: Hash[Symbol | String, untyped]
      properties = %w[name as region version_id version_stage].to_h { |key| [key, string] }
      properties.merge!(type: { enum: %w[plaintext key_value binary] }, cache_ttl: { type: "number", minimum: 0 },
        prefix: { type: "string" }, only: { type: "array", items: string }, optional: { type: "boolean" },
        mapping: { type: "object", additionalProperties: string }, flatten: { type: "boolean" })
      item = { type: "object", required: %w[name type], additionalProperties: false, properties: properties }
      { type: "object", additionalProperties: false, required: ["secrets"], properties: { region: string,
        prefix: { type: "string" }, secrets: { type: "array", minItems: 1, items: item } } }
    end
  end
end
