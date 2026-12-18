# frozen_string_literal: true

module AwsSecretsManager
  # A bounded set of threads shared by multiple read groups.
  class WorkerPool
    include Redacted

    attr_reader :size

    def initialize(size)
      @size = size
      @work = Queue.new
      @threads = Array.new(size) do
        Thread.new do
          while (job = @work.pop)
            job.call
          end
        end
      end
    end

    # Wait for this group alone and propagate its first failure.
    def run(tasks, &operation)
      return tasks.each(&operation) if @threads.include?(Thread.current)

      done = Queue.new
      tasks.each do |task|
        @work << lambda do
          operation.call(task)
          done << nil
        rescue StandardError => error
          done << error
        end
      end
      failure = Array.new(tasks.size) { done.pop }.compact.first
      raise failure if failure
    rescue ClosedQueueError
      raise StaleLoadError, "Worker pool closed", cause: nil
    end

    # Finish accepted jobs and release workers.
    def close(wait: true)
      @work.close
      @threads.each(&:join) if wait && !@threads.include?(Thread.current)
    end
  end
end
