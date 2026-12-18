# frozen_string_literal: true

module AwsSecretsManager
  # Serve a value-free Rack probe backed only by local load state.
  class Readiness
    include Redacted

    def initialize(app, manager: AwsSecretsManager, path: "/ready")
      @app = app
      @manager = manager
      @path = path
    end

    # Handle the selected path and delegate other requests.
    def call(env)
      return @app.call(env) unless env["PATH_INFO"] == @path

      status = @manager.health[:status]
      [status == :healthy ? 200 : 503, { "content-type" => "application/json", "cache-control" => "no-store" },
        [JSON.generate(status: status)]]
    end
  end
end
