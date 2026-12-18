# frozen_string_literal: true

module AwsSecretsManager
  # Groups requests by region and preserves caller order.
  module BatchFetcher
    include BatchPlanner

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
