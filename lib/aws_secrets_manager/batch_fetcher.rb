# frozen_string_literal: true

module AwsSecretsManager
  module BatchFetcher
    private

    def read_uncached(definitions, settings)
      return definitions.map { |secret| read_secret(secret, settings) } unless settings.batch

      definitions.each_slice(20).flat_map do |group|
        region = group.first.fetch(:region, settings.region)
        eligible = group.all? do |item|
          !item[:version_id] && !item[:version_stage] && item.fetch(:region, settings.region) == region
        end
        if eligible && group.size > 1 && group.uniq { |item| item[:name] }.size == group.size
          Fetcher.new(connection(region, settings)).batch(group)
        else
          group.map { |item| read_secret(item, settings) }
        end
      end
    end

    def connection(region, settings)
      LOCK.synchronize do
        check_revision!(settings)
        @requests = (@requests || 0) + 1
        client(region)
      end
    end

    def read_secret(secret, settings)
      Fetcher.new(connection(secret.fetch(:region, settings.region), settings)).fetch(secret)
    end
  end
end
