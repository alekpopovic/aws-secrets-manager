#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
container=$(docker run --rm -d -p 127.0.0.1::6379 redis:7.4-alpine)
trap 'docker stop "$container" >/dev/null' EXIT
endpoint=$(docker port "$container" 6379/tcp)
export ASM_REDIS_PORT="${endpoint##*:}"
for attempt in {1..20}; do
  if docker exec "$container" redis-cli ping | grep -q PONG; then
    bundle exec ruby -Ilib integration/redis.rb
    exit 0
  fi
  sleep 1
done
exit 1
