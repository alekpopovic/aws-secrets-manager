# Build from the repository root with docker build -f examples/docker/Dockerfile .
FROM ruby:3.4-slim
WORKDIR /app
COPY lib lib
COPY sig sig
COPY exe exe
COPY aws_secrets_manager.gemspec README.md CHANGELOG.md LICENSE.txt ./
RUN gem build aws_secrets_manager.gemspec && gem install ./*.gem --no-document
COPY examples/docker/secrets.yml config/secrets_manager.yml
USER 65534
ENTRYPOINT ["aws-secrets-manager"]
CMD ["validate"]
