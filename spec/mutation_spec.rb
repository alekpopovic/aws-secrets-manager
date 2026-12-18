# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Cache) do
  it "invalidates all versions of one name while retaining other names" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 60
    keys = [{ name: "one" }, { name: "two" }, { name: "one", version: 1 }]
    subject.lookup(keys, settings) { %w[a b c] }
    subject.invalidate("one")
    result = subject.lookup(keys, settings) do |missing|
      expect(missing).to(eq([keys.first, keys.last]))
      %w[d e]
    end
    expect(result).to(eq(%w[d b e]))
  end
end

RSpec.describe(AwsSecretsManager::Validator) do
  it "accepts string subclasses but rejects only-whitespace identifiers" do
    expect(described_class.string?(Class.new(String).new("a"))).to(be(true))
    ["", " \t ", nil, 123].each { |value| expect(described_class.string?(value)).to(be(false)) }
  end
end

RSpec.describe(AwsSecretsManager::ConflictDetector) do
  it "compares original field identity and current value before a rotation" do
    writer = AwsSecretsManager::EnvWriter.new
    writer.add("db", { "field" => "new" })
    expect(writer.plan(overwrite: false)[:create]).to(eq(["FIELD"]))
    ENV["FIELD"] = "old"
    expect(writer.plan(overwrite: true)[:update]).to(eq(["FIELD"]))
    expect(writer.plan(overwrite: false, on_conflict: :skip)[:skip]).to(eq(["FIELD"]))
    owned = { "FIELD" => [[nil, "db", "field", :projection], "old"] }
    expect(writer.plan(overwrite: false, owned: owned)[:update]).to(eq(["FIELD"]))
    [0, 1, 2].each do |index|
      source = owned["FIELD"].first.dup
      source[index] = "other"
      expect(writer.plan(overwrite: false, owned: { "FIELD" => [source, "old"] })[:conflicts]).to(eq(["FIELD"]))
    end
    ENV["FIELD"] = "manual"
    expect(writer.plan(overwrite: false, owned: owned)[:conflicts]).to(eq(["FIELD"]))
    ENV["FIELD"] = "new"
    expect(writer.plan(overwrite: false)[:skip]).to(eq(["FIELD"]))
  end
end

RSpec.describe(AwsSecretsManager::Cache, "in-flight invalidation") do
  it "detaches identical uncached leaders before a nested lookup" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.coalesce = true
    key = [{ name: "x" }]
    subject.lookup(key, settings) do
      subject.invalidate("x")
      expect(subject.lookup(key, settings) { ["new"] }).to(eq(["new"]))
      ["old"]
    end
  end

  it "wakes the correct waiter without detaching unrelated fills" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 10
    keys = [{ name: "one" }, { name: "two" }]
    subject.lookup(keys, settings) do
      waiter = Thread.new { subject.lookup([keys.first], settings) { ["new"] } }
      Timeout.timeout(1) { Thread.pass until waiter.status == "sleep" }
      subject.invalidate("one")
      expect(Timeout.timeout(1) { waiter.value }).to(eq(["new"]))
      ["old", "other"]
    ensure
      waiter&.kill&.join
    end
    expect(subject.lookup(keys, settings)).to(eq(["new", "other"]))
  end
end

RSpec.describe(AwsSecretsManager::RefreshSchedule) do
  it "bounds exponential delays and resets jitter" do
    schedule = described_class.new(2, 0.5, random: -> { 0.25 })
    expect(schedule.delay).to(eq(2.25))
    [4, 8, 16, 32, 32].each do |base|
      schedule.backoff
      expect(schedule.delay).to(eq(base * 1.125))
    end
    schedule.reset
    expect(schedule.delay).to(eq(2.25))
  end
end
