# frozen_string_literal: true

require "aws_secrets_manager"
require "optparse"
require_relative "commands"

module AwsSecretsManager
  # Command line interface for YAML-based deployments.
  class CLI
    include Redacted

    def initialize(manager = Manager.new)
      @manager = manager
    end

    # Return a process exit status. Never print response bodies or exception messages.
    def run(arguments)
      args = arguments.dup
      command = args.shift
      path = "config/secrets_manager.yml"
      environment = nil
      json = quiet = help = false
      commands = Commands::HELP
      parser = OptionParser.new do |options|
        options.banner = "aws-secrets-manager #{commands.key?(command) ? command : commands.keys.join("|")} [options]"
        options.separator(commands[command]) if commands.key?(command)
        options.on("-c", "--config FILE") { |file| path = file }
        options.on("-e", "--environment NAME") { |name| environment = name }
        options.on("--quiet") { quiet = true }
        options.on("--json") { json = true }
        options.on("--no-color") {}
        options.on("-h", "--help") { help = true }
      end
      parser.order!(args)
      if help || [nil, "help", "--help", "-h"].include?(command)
        puts parser
        return 0
      end
      command = "version" if command == "--version"
      raise ValidationError unless commands.key?(command)
      raise ValidationError unless command == "exec" ? !args.empty? : command == "completion" || args.empty?

      unless Commands::OFFLINE.include?(command)
        @manager.config.load_yaml(path, environment: environment)
        @manager.validate!
      end
      if command == "exec"
        @manager.load!
        exec([args.first, args.first], *args.drop(1))
      else
        result = Commands.new(@manager).call(command, path, args, json)
        puts(json || !result.is_a?(String) ? JSON.generate(result) : result) unless quiet
      end
      0
    rescue StandardError => error
      warn(json ? JSON.generate(error: error.class.name) : "aws-secrets-manager failed (#{error.class})") unless quiet
      case error
      when ConfigurationError then 2
      when SecretNotFoundError, AccessDeniedError, CredentialsError then 3
      when FetchError then 4
      else 1
      end
    end
  end
end
