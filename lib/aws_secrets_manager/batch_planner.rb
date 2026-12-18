# frozen_string_literal: true

module AwsSecretsManager
  # Partition compatible versionless reads by region and service batch size.
  module BatchPlanner
    private

    def grouped_tasks(definitions)
      # @type var tasks: Array[Array[Integer]]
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
  end
end
