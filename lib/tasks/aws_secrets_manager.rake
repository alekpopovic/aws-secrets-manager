# frozen_string_literal: true

namespace :aws_secrets_manager do
  desc "Validate the configured secret definitions"
  task validate: :environment do
    AwsSecretsManager.validate!
    puts "Configuration valid"
  end

  desc "List configured identifiers and types without reading values"
  task list: :validate do
    AwsSecretsManager.config.secrets.each { |item| puts "#{item[:type]} #{item[:name].dump}" }
  end

  desc "Check access to secret metadata"
  task doctor: :validate do
    AwsSecretsManager.config.secrets.each do |item|
      present = AwsSecretsManager.exists?(item[:name], **item.slice(:region))
      abort "Required secret unavailable" unless present || item[:optional]

      puts present ? "Available" : "Optional secret missing"
    end
  end
end

namespace :aws_secrets_manager do
  desc "Preview ENV operations without displaying values"
  task plan: :environment do
    puts JSON.generate(AwsSecretsManager.plan)
  end

  desc "Warm the configured cache without exporting secrets"
  task preload: :environment do
    puts "Preloaded #{AwsSecretsManager.preload!} secrets"
  end

  desc "Invalidate the specified logical secret name in the configured cache"
  task :invalidate, [:name] => :environment do |_, args|
    abort "Expected a logical secret name" if args[:name].to_s.strip.empty?

    AwsSecretsManager.invalidate!(args[:name])
    puts "Cache invalidated"
  end

  desc "Show the default region circuit status without contacting AWS"
  task circuit: :environment do
    puts AwsSecretsManager.circuit_status
  end

  desc "Show local secret loader status"
  task health: :environment do
    puts JSON.generate(AwsSecretsManager.health)
  end
end
