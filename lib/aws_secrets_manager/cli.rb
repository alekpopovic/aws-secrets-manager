# frozen_string_literal: true

require "aws_secrets_manager"
require "optparse"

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
      parser = OptionParser.new do |options|
        options.banner = "aws-secrets-manager validate|doctor|list|plan|version|exec [options] [-- command args]"
        options.on("-c", "--config FILE") { |file| path = file }
        options.on("-e", "--environment NAME") { |name| environment = name }
      end
      case command
      when "version", "--version" then puts VERSION
      when "help", "--help", nil then puts parser
      when "validate", "doctor", "list", "plan", "exec"
        parser.order!(args)
        raise ValidationError unless args.empty? == (command != "exec")

        @manager.config.load_yaml(path, environment: environment)
        @manager.validate!
        dispatch(command, args)
      else raise ValidationError
      end
      0
    rescue StandardError => error
      warn "aws-secrets-manager failed (#{error.class})"
      1
    end

    private

    def dispatch(command, args)
      case command
      when "validate" then puts "Configuration valid"
      when "list"
        @manager.config.secrets.each { |item| puts "#{item[:type]} #{item[:name].dump}" }
      when "doctor"
        @manager.config.secrets.each do |item|
          present = @manager.exists?(item[:name], **item.slice(:region))
          raise SecretNotFoundError unless present || item[:optional]
        end
        puts "Required secrets available"
      when "plan" then puts JSON.generate(@manager.plan)
      when "exec"
        @manager.load!
        exec([args.first, args.first], *args.drop(1))
      end
    end
  end
end
