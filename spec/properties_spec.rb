# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Cache, "generated traces") do
  it "matches an independent LRU model across randomized reads and invalidations" do
    rng = Random.new(211)
    config = AwsSecretsManager::Config::Configuration.new
    config.cache_ttl = 3600
    config.cache_size = 8
    model = {}
    500.times do |iteration|
      name = rng.rand(16).to_s
      if rng.rand(5).zero?
        subject.invalidate(name)
        model.delete(name)
      else
        value = model.delete(name) || iteration.to_s
        model[name] = value
        model.shift if model.size > 8
        actual = subject.lookup([{ name: name }], config) { [iteration.to_s] }
        expect(actual).to(eq([value]))
      end
      expect(subject.stats[:cache_entries]).to(eq(model.size))
    end
  end
end

RSpec.describe(AwsSecretsManager::EnvWriter, "atomic projections") do
  it "preserves all fields on conflicts at arbitrary positions" do
    rng = Random.new(2026)
    50.times do |iteration|
      fields = Array.new(8) { |index| "ASM_#{iteration}_#{index}" }
      ENV[fields.sample(random: rng)] = "external"
      original = ENV.to_h
      writer = described_class.new
      writer.add("a", fields.to_h { |name| [name, "value"] })
      expect { writer.write(overwrite: false) }.to(raise_error(AwsSecretsManager::EnvConflictError))
      expect(ENV.to_h).to(eq(original))
    end
  end
end
