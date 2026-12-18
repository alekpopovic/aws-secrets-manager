# frozen_string_literal: true

require "rubygems/package"
require "digest"
require "open-uri"
require "timeout"

path = ARGV.fetch(0)
spec = Gem::Package.new(path).spec
abort "Unexpected gem" unless spec.name == "aws-secrets-manager"

url = "https://rubygems.org/downloads/#{spec.file_name}"
digest = Digest::SHA256.file(path).hexdigest
12.times do |attempt|
  begin
    published = URI.open(url, open_timeout: 10, read_timeout: 15, &:read)
    abort "Registry checksum mismatch" unless Digest::SHA256.hexdigest(published) == digest

    puts "Verified #{spec.file_name} SHA-256 #{digest}"
    exit 0
  rescue OpenURI::HTTPError, Timeout::Error, SocketError
    raise if attempt == 11

    sleep 5
  end
end
