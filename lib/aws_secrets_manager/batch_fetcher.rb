# frozen_string_literal: true

module AwsSecretsManager
  # Groups requests by region and preserves caller order.
  module BatchFetcher
    private

    def read_uncached(definitions, settings)
      return read_singles(definitions, settings) unless settings.batch

      groups = definitions.each_index.group_by { |index| definitions[index][:region] }
      results = Array.new(definitions.size)
      groups.each do |region, indices|
        batchable, single = indices.partition do |index|
          !definitions[index][:version_id] && !definitions[index][:version_stage]
        end
        batchable.each_slice(20) do |slice|
          items = definitions.values_at(*slice)
          if slice.size > 1 && items.uniq { |item| item[:name] }.size == items.size
            values = Fetcher.new(connection(region, settings)).batch(items)
            slice.zip(values).each { |index, value| results[index] = value }
          else
            single.concat(slice)
          end
        end
        single.each { |index| results[index] = read_secret(definitions[index], settings) }
      end
      results
    end

    def read_singles(definitions, settings)
      return definitions.map { |item| read_secret(item, settings) } if settings.concurrency == 1 || definitions.one?

      results = Array.new(definitions.size)
      work = Queue.new
      definitions.each_index { |index| work << index }
      work.close
      errors = Queue.new
      workers = Array.new([settings.concurrency, definitions.size].min) do
        Thread.new do
          while (index = work.pop)
            results[index] = read_secret(definitions[index], settings)
          end
        rescue StandardError => error
          errors << error
          work.clear
        end
      end
      workers.each(&:join)
      raise errors.pop unless errors.empty?

      results
    end

    def connection(region, settings)
      @lock.synchronize do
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
