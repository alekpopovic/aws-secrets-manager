# frozen_string_literal: true

module AwsSecretsManager
  # Groups requests by region and preserves caller order.
  module BatchFetcher
    private

    def read_uncached(definitions, settings)
      tasks = settings.batch ? grouped_tasks(definitions) : definitions.each_index.map { |index| [index] }
      results = Array.new(definitions.size)
      run_tasks(tasks, settings.concurrency) do |indices|
        items = definitions.values_at(*indices)
        if indices.one?
          results[indices.first] = read_secret(items.first, settings)
        else
          values = measure(settings, :batch_fetch, items.size) do
            Fetcher.new(connection(items.first[:region], settings), settings).batch(items)
          end
          indices.zip(values).each { |index, value| results[index] = value }
        end
      end
      results
    end

    def grouped_tasks(definitions)
      tasks = []
      definitions.each_index.group_by { |index| definitions[index][:region] }.each_value do |indices|
        batchable, single = indices.partition do |index|
          !definitions[index][:version_id] && !definitions[index][:version_stage]
        end
        batchable.each_slice(20) do |slice|
          if slice.uniq { |index| definitions[index][:name] }.size == slice.size
            tasks << slice
          else
            single.concat(slice)
          end
        end
        single.each { |index| tasks << [index] }
      end
      tasks
    end

    def run_tasks(tasks, limit, &operation)
      return tasks.each(&operation) if limit == 1 || tasks.one?

      work = Queue.new
      tasks.each { |task| work << task }
      work.close
      errors = Queue.new
      workers = Array.new([limit, tasks.size].min) do
        Thread.new do
          while (task = work.pop)
            operation.call(task)
          end
        rescue StandardError => error
          errors << error
          work.clear
        end
      end
      workers.each(&:join)
      raise errors.pop unless errors.empty?
    end

    def connection(region, settings)
      @lock.synchronize do
        check_revision!(settings)
        @requests = (@requests || 0) + 1
        client(region)
      end
    end

    def read_secret(secret, settings)
      Fetcher.new(connection(secret.fetch(:region, settings.region), settings), settings).fetch(secret)
    end
  end
end
