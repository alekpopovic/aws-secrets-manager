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

RSpec.describe(AwsSecretsManager::KeyNormalizer) do
  subject(:normalizer) { Object.new.extend(described_class) }

  it "keeps portable identifiers and resolves multiple boundaries" do
    expect(normalizer.send(:normalize, "HTTPServerXMLParser---apiKeyName")).to(eq("HTTP_SERVER_XML_PARSER_API_KEY_NAME"))
    expect(normalizer.send(:normalize, "demo1Api_Name2")).to(eq("DEMO1_API_NAME2"))
    expect(normalizer.send(:normalize, "db.host-name")).to(eq("DB_HOST_NAME"))
    expect(normalizer.send(:normalize, "Z")).to(eq("Z"))
    expect(normalizer.send(:normalize, "_")).to(eq("_"))
    ["0demo", ""].each do |invalid|
      expect { normalizer.send(:normalize, invalid) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError, "Invalid environment key"))
    end
  end
end
