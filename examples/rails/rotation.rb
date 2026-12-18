# frozen_string_literal: true

# A dedicated connection class avoids replacing unrelated pools.
# Call reconnect from the application after draining active jobs and requests.
class ReportingRecord < ActiveRecord::Base
  self.abstract_class = true

  class << self
    # Validate the new connection at the application's maintenance boundary.
    def reconnect
      establish_connection(adapter: "postgresql", host: ENV.fetch("REPORT_HOST"),
        database: ENV.fetch("REPORT_DATABASE"), username: ENV.fetch("REPORT_USER"), password: ENV.fetch("REPORT_PASSWORD"))
      with_connection(&:verify!)
    end
  end
end

# Application code consumes this signal after draining work in this process.
REPORTING_CHANGES = Queue.new
AwsSecretsManager.config.secret("reporting", type: :key_value, prefix: "REPORT_",
  only: %w[host database user password], on_change: ->(_keys) { REPORTING_CHANGES << true })
