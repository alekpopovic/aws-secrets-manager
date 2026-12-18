# frozen_string_literal: true

module AwsSecretsManager
  # Derive immutable source identities for configured exports.
  module Projection
    private

    def projections_for(definitions, settings)
      definitions.map do |item|
        settings.immutable({ region: settings.region, prefix: settings.prefix }.merge(item).merge(name: settings.identifier(item[:name]))
          .slice(:region, :name, :type, :prefix, :mapping, :as, :only, :flatten, :version_id, :version_stage))
      end
    end
  end
end
