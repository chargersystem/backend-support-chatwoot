require 'rails_helper'

RSpec.describe Chargersystem::SupportAiSetup do
  let(:env) do
    {
      'CHATWOOT_ACCOUNT_NAME' => 'ChargerSystem', 'CHATWOOT_ADMIN_EMAIL' => 'admin@example.com', 'CHATWOOT_ADMIN_PASSWORD' => 'Password1!',
      'TELEGRAM_BOT_TOKEN' => '123:test', 'TELEGRAM_INBOX_NAME' => 'ChargerSystem Telegram', 'CHATWOOT_AGENT_BOT_NAME' => 'ChargerSystem AI Bot',
      'GATEWAY_PUBLIC_URL' => 'http://ai-gateway-api:3456', 'CHATWOOT_WEBHOOK_SECRET' => 'secret', 'CHATWOOT_BOT_TOKEN' => 'bot-token',
      'FRONTEND_URL' => 'https://desk.test'
    }
  end
  let(:telegram_webhook) { 'https://desk.test/webhooks/telegram/123:test' }

  before do
    stub_request(:any, %r{api\.telegram\.org/bot123:test}).to_return(
      status: 200, body: { ok: true, result: { url: telegram_webhook, username: 'bot', first_name: 'bot' } }.to_json,
      headers: { 'Content-Type' => 'application/json' }
    )
  end

  def run(apply:)
    setup = described_class.new(env: env, apply: apply)
    [setup.run, setup.results.find { |result| result.step == 'tablets' }.status]
  end

  it 'creates the tablet inbox on an empty installation and keeps it on the next deploy' do
    expect(run(apply: true)).to eq([true, 'created'])
    expect(TabletInbox.first).to be_ready
    expect { expect(run(apply: true)).to eq([true, 'ok']) }.not_to(change(Inbox, :count))
  end

  it 'adds the tablet inbox to an installation that has only Telegram' do
    run(apply: true)
    TabletInbox.first.inbox.destroy!
    AgentBot.find_by!(name: Tablets::SetupService::LOCAL_BOT).destroy!

    expect(run(apply: false)).to eq([false, 'missing'])
    expect(TabletInbox.exists?).to be(false)
    expect(run(apply: true)).to eq([true, 'created'])
  end
end
