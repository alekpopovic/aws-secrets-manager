#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
container=$(docker run --rm -d -p 127.0.0.1::4566 -e SERVICES=secretsmanager localstack/localstack:4.10.0)
trap 'docker stop "$container" >/dev/null' EXIT
export LOCALSTACK_ENDPOINT="http://$(docker port "$container" 4566/tcp)"
curl -fsS --retry 15 --retry-all-errors --retry-delay 2 "$LOCALSTACK_ENDPOINT/_localstack/health" >/dev/null
bundle exec ruby -Ilib integration/localstack.rb
