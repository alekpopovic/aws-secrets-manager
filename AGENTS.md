# Codex instructions

These instructions apply throughout the aws-secrets-manager repository.

## Every user prompt

1. Check `git status --short --branch` and the current branch's upstream before editing. Preserve existing user changes.
2. Complete the request and run relevant checks. Review the diff, stage only the work for this prompt and inspect `git diff --cached` and `git diff --cached --check`. Use partial staging when changes overlap.
3. **Commit and push after every prompt**, including questions and reviews. Use a concise English commit subject describing the outcome. If the prompt produced no file changes, make an empty commit with `git commit --allow-empty -m "…"`. Keep private prompt text and sensitive data out of commit messages.
4. Push the current branch to its upstream with `git push`. For a new branch without an upstream, use `git push -u origin HEAD`. Never force-push or publish tags as part of this routine.
5. Verify the remote branch tip matches `git rev-parse HEAD` and check the working tree again. Report checks, commit ID and push status in the user's language. If blocked, preserve the work and explain what remains.

## Development

- Use the Ruby version in `.ruby-version` and run `bin/setup` to install dependencies. Keep compatibility with Ruby 3.3 and newer. Leave `Gemfile.lock` local so CI can resolve each Rails version.
- Start with `lib/aws_secrets_manager.rb` and `lib/aws_secrets_manager/`. See ARCHITECTURE.md for read, cache and ENV write paths. Keep the module and Manager APIs consistent. Update `sig/`, documentation and examples when public behavior changes.
- Keep network I/O outside the ENV monitor. Preserve revision checks, source ownership and rollback when changing loads or rotation.
- Use stubbed AWS clients and synthetic fixtures. Never log or commit secret values, credentials or local environment files. Keep integration tests offline unless the user explicitly requests an isolated external test.
- Follow CONTRIBUTING.md for optional quality checks and release procedures. A version tag triggers publication.

## Verification

- Add or update regression examples in `spec/` for behavior changes. Run focused examples with `bundle exec rspec path/to/spec.rb`.
- Run `COVERAGE_GATE=1 bundle exec rake` for RSpec and RuboCop. Coverage minimums are 99% of lines and 98% of branches.
- Check relevant integrations with `bundle exec ruby -Ilib integration/rails.rb`, `integration/examples.rb` or `integration/stress.rb` using the same Ruby invocation. See `.github/workflows/main.yml` for the full matrix.
