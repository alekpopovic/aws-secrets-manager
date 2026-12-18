# frozen_string_literal: true

module AwsSecretsManager
  module BatchFetcher
    private

    def read_uncached(definitions, settings)
      return definitions.map { |secret| read_secret(secret, settings) } unless settings.batch

      groups = definitions.each_index.group_by { |i| definitions[i][:region] }
      results = Array.new(definitions.size)
      groups.each do |region, indices|
        batchable, single = indices.partition do |i|
          !definitions[i][:version_id] && !definitions[i][:version_stage]
        end
        batchable.each_slice(20) do |slice|
          items = definitions.values_at(*slice)
          if slice.size > 1 && items.uniq { |item| item[:name] }.size == items.size
            values = Fetcher.new(connection(region, settings)).batch(items)
            slice.zip(values).each { |i, value| results[i] = value }
          else
            single.concat(slice)
          end
        end
        single.each { |i| results[i] = read_secret(definitions[i], settings) }
      end
      results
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
