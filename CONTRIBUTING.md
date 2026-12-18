# Development

Use the Ruby version in .ruby-version. Run bin/setup, then bundle exec rake for randomized RSpec examples and RuboCop. Open coverage/index.html for line coverage. Run bundle exec rspec --seed NUMBER to reproduce an ordering failure.

Tests use SDK stub responses. Supply a client with config.client or use config.client_options = { stub_responses: true }. Do not put production values in fixtures. Run bundle exec ruby -Ilib -raws_secrets_manager -e 'puts AwsSecretsManager::VERSION' for a local smoke test.

The development lockfile is local so each CI matrix entry can resolve its own Rails version. Set RAILS_VERSION before bundling to exercise another line.

## Release

Verify the version, changelog, green CI and registry permissions. Set up [RubyGems trusted publishing](https://guides.rubygems.org/trusted-publishing/) for this repository and gem-push.yml before tagging. A pushed vVERSION tag runs the test workflow, checks the version, builds one gem and publishes it to RubyGems and GitHub Packages. Do not also run rake release.

Follow the [code of conduct](CODE_OF_CONDUCT.md).
