# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "asynchronous reads") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }
  let(:started) { Queue.new }
  let(:release) { Queue.new }

  after do
    release.close
    manager.close
  end

  def pause_first_read
    sdk.stub_responses(:get_secret_value, lambda { |_|
      started << true
      release.pop
      { secret_string: "sensitive" }
    }, { secret_string: "second" })
    future = manager.fetch_async("demo")
    Timeout.timeout(3) { started.pop }
    future
  end

  it "bounds the wait without cancelling or logging the result" do
    future = pause_first_read
    expect(future.ready?).to(be(false))
    expect { future.value(timeout: -1) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect { future.value(timeout: 0.001) }.to(raise_error(AwsSecretsManager::FetchError))
    release << true
    expect(future.value(timeout: 3)).to(eq("sensitive"))
    expect(future.value).to(eq("sensitive"))
    expect(future.ready?).to(be(true))
    expect(future.inspect).not_to(include("sensitive"))
    expect(ENV.key?("DEMO")).to(be(false))
  end

  it "copies mutable inputs before queueing and retains configured order" do
    first = pause_first_read
    name = +"original"
    list = [{ name: name, type: :plaintext }]
    queued = manager.fetch_all_async(list)
    name.clear
    list.clear
    release << true
    expect(first.value).to(eq("sensitive"))
    expect(queued.value).to(eq("original" => "second"))
    expect(sdk.api_requests.last[:params][:secret_id]).to(eq("original"))
    manager.config.secret("a")
    manager.config.secret("b")
    manager.config.concurrency = 2
    expect(manager.fetch_all_async.value.keys).to(eq(%w[a b]))
    expect { manager.fetch_all_async([*manager.config.secrets, manager.config.secrets.first]).value }
      .to(raise_error(AwsSecretsManager::ValidationError))
  end

  it "reports SDK failures and optional misses on the default API" do
    sdk.stub_responses(:get_secret_value, "AccessDeniedException", "ResourceNotFoundException")
    AwsSecretsManager.config.client = sdk
    future = AwsSecretsManager.fetch_async("demo")
    expect { future.value }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    expect(AwsSecretsManager.fetch_async("none", optional: true).value).to(be_nil)
    allow(Process).to(receive(:pid).and_return(-1))
    expect { future.value }.to(raise_error(AwsSecretsManager::StaleLoadError))
  end

  it "rejects surplus jobs and prevents accepted jobs from crossing credential changes" do
    first = pause_first_read
    jobs = Array.new(64) { manager.fetch_async("pending") }
    expect { manager.fetch_async("extra") }.to(raise_error(AwsSecretsManager::FetchError, /queue/))
    manager.configure { |config| config.client_options = { stub_responses: true, retry_limit: 1 } }
    release << true
    [first, *jobs].each do |job|
      expect { job.value(timeout: 3) }.to(raise_error(AwsSecretsManager::StaleLoadError))
    end
    expect(sdk.api_requests.size).to(eq(1))
  end

  it "rejects recursive submissions instead of blocking a worker" do
    sdk.stub_responses(:get_secret_value, ->(*) { manager.fetch_async("other") })
    expect { manager.fetch_async("demo").value(timeout: 3) }.to(raise_error(AwsSecretsManager::ConfigurationError, /Recursive/))
  end
end

RSpec.describe(AwsSecretsManager::Manager, "circuit recovery") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }

  after { manager.close }

  it "allows one probe and reopens after a failed probe" do
    now = 0
    manager.config.clock = -> { now }
    expect(manager.circuit_status).to(eq(:disabled))
    manager.config.circuit_threshold = 1
    expect(manager.circuit_status).to(eq(:closed))
    probe = lambda do |_|
      expect(manager.circuit_status).to(eq(:half_open))
      expect { manager.fetch("parallel") }.to(raise_error(AwsSecretsManager::TransientError, /open/))
      { secret_string: "back" }
    end
    manager.client.stub_responses(:get_secret_value, "ThrottlingException", "ThrottlingException", probe)
    2.times do
      expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::TransientError))
      expect(manager.circuit_status).to(eq(:open))
      expect(manager.circuit_status(region: "eu-west-2")).to(eq(:closed))
      now += 31
    end
    expect(manager.fetch("db")).to(eq("back"))
    expect(manager.circuit_status).to(eq(:closed))
    expect(manager.client.api_requests.size).to(eq(3))
  end

  it "ignores late success and supports an explicit reset" do
    manager.config.circuit_threshold = 1
    gate = Queue.new
    started = Queue.new
    manager.client.stub_responses(:get_secret_value, lambda { |_|
      started << true
      gate.pop
      { secret_string: "late" }
    }, "ThrottlingException")
    late = manager.fetch_async("one")
    Timeout.timeout(3) { started.pop }
    expect { manager.fetch("two") }.to(raise_error(AwsSecretsManager::TransientError))
    gate << true
    expect(late.value).to(eq("late"))
    expect(manager.circuit_status).to(eq(:open))
    expect(manager.reset_circuit!).to(be(true))
    expect(manager.circuit_status).to(eq(:closed))
  ensure
    gate.close
  end
end
