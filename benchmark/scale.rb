# frozen_string_literal: true

require "aws_secrets_manager"
require "objspace"

# Assess local cache overhead independently of AWS network latency.
puts %w[entries allocations heap_delta_bytes p50_us p95_us p99_us].join(",")
[10, 100, 1_000, 10_000].each do |size|
  settings = AwsSecretsManager::Config::Configuration.new
  settings.cache_size = size
  settings.cache_ttl = 3600
  keys = Array.new(size) { |index| { name: index.to_s } }
  cache = AwsSecretsManager::Cache.new
  GC.start
  heap = ObjectSpace.memsize_of_all
  cache.lookup(keys, settings) { keys.map { |key| [key[:name], "x" * 128] } }
  GC.start
  retained = ObjectSpace.memsize_of_all - heap
  initial = GC.stat(:total_allocated_objects)
  samples = Array.new(500) do |index|
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    cache.lookup([keys[index % size]], settings) { raise "Unexpected miss" }
    (Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start) / 1000.0
  end.sort
  allocations = GC.stat(:total_allocated_objects) - initial
  puts [size, allocations, retained, *samples.values_at(249, 474, 494)].join(",")
end
