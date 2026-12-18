# Development

Use the Ruby version in .ruby-version. Run bin/setup, then bundle exec rake for randomized RSpec examples and RuboCop. Open coverage/index.html for line coverage. Run bundle exec rspec --seed NUMBER to reproduce an ordering failure.

Tests use SDK stub responses. Supply a client with config.client or use config.client_options = { stub_responses: true }. Do not put production values in fixtures. Run bundle exec ruby -Ilib -raws_secrets_manager -e 'puts AwsSecretsManager::VERSION' for a local smoke test.

The development lockfile is local so each CI matrix entry can resolve its own Rails version. Set RAILS_VERSION before bundling to exercise another line.

## Release

Verify the version, changelog, green CI and registry permissions. Owner follow-up for [RubyGems trusted publishing](https://guides.rubygems.org/trusted-publishing/) is deferred. See ROADMAP.md. If the trusted credentials step fails, the release job falls back to the existing RUBYGEMS_AUTH_TOKEN repository secret. The workflow records a checksum and saves the tested gem as an artifact. A pushed vVERSION tag runs the test workflow, checks the version, builds one gem and publishes it to RubyGems and GitHub Packages. Do not also run rake release.

Follow the [code of conduct](CODE_OF_CONDUCT.md).

## Additional checks

The minimums are 99% line and 98% branch coverage. Run the full coverage gate with `COVERAGE_GATE=1 bundle exec rake`. Use `bundle exec ruby -Ilib integration/rails.rb` for application boot. Run `integration/localstack.rb` the same way with LOCALSTACK_ENDPOINT set to an isolated http://127.0.0.1:PORT instance. The script uses dummy credentials and deletes only secrets created by this test. The benchmark in benchmark/reads.rb compares in-process cache hits with a stub SDK.

For optional tooling, export QUALITY_TOOLS=1 and run bundle install. CI checks all library files and API usage examples with Steep and validates the shipped RBS declarations. Run these from the repository root.

```sh
bundle exec rbs -r monitor -I sig validate
bundle exec steep check -j 2
bundle exec yard doc --fail-on-warning
bundle exec reek --smell UncommunicativeVariableName lib
bundle exec mutant run --usage opensource -j 2 -I lib -r aws_secrets_manager --integration rspec 'AwsSecretsManager::KeyNormalizer#normalize'
```

Use the open-source mutation testing mode for contributions to this open-source project. The mutation gate targets key normalization. Run a broader Reek review with bundle exec reek lib. The full report is advisory.

## Optional live read

The automated suite uses SDK stubs and loopback LocalStack. To test an existing dedicated AWS test account, set ASM_TEST_PROFILE to a named shared credentials profile, ASM_TEST_REGION to its region and ASM_TEST_SECRET_ARN to a full ARN for a disposable plaintext test value. Run `bundle exec ruby -Ilib integration/aws_read.rb`. It reads only the named value and never prints the response. Do not point it at production or paste credentials into issues.

For broader mutation analysis, use `QUALITY_TOOLS=1 bundle exec ruby integration/mutations.rb`. CI requires a complete run with at least 98% mutation coverage across six selected methods in addition to the strict normalization check.

Dispatching the Release workflow manually checks OIDC from main and skips publication. A pushed version tag runs the publication path. Verify the checksum from the workflow artifact against RubyGems with `ruby integration/verify_release.rb path/to/gem`.
