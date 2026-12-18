# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::EnvWriter, "normalization properties") do
  it "produces stable legal names for generated words and separators" do
    random = Random.new(42)
    200.times do
      alphabet = ("a".."z").to_a
      words = Array.new(random.rand(2..6)) { alphabet.sample(5, random: random).join }
      key = words.join(["-", "..", "/", " ", "_"].sample(random: random))
      target = words.join("_").upcase
      [key, target].each do |name|
        writer = described_class.new
        writer.add(name, "test")
        expect(writer.sources.keys).to(eq([target]))
      end
    end
  end
end
