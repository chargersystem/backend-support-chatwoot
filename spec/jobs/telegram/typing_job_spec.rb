require 'rails_helper'

RSpec.describe Telegram::TypingJob do
  let(:account) { create(:account) }
  let(:telegram_channel) { create(:channel_telegram, account: account) }
  let(:telegram_inbox) { create(:inbox, channel: telegram_channel, account: account) }
  let(:conversation) do
    create(:conversation, account: account, inbox: telegram_inbox, additional_attributes: { 'chat_id' => '42' })
  end
  let(:key) { TelegramTypingListener.key(conversation.id) }
  let!(:chat_action) do
    stub_request(:post, "https://api.telegram.org/bot#{telegram_channel.bot_token}/sendChatAction")
      .with(body: { chat_id: '42', action: 'typing' })
      .to_return(status: 200, body: '{"ok":true}', headers: { 'Content-Type' => 'application/json' })
  end

  before { Redis::Alfred.delete(key) }

  it 'sends typing and schedules the next one while typing is on' do
    Redis::Alfred.set(key, 1, ex: 60)
    expect { described_class.perform_now(conversation.id) }
      .to have_enqueued_job(described_class).with(conversation.id)
    expect(chat_action).to have_been_requested.once
  end

  it 'stops when typing is off' do
    expect { described_class.perform_now(conversation.id) }.not_to have_enqueued_job(described_class)
    expect(chat_action).not_to have_been_requested
  end

  it 'keeps the loop when Telegram fails' do
    stub_request(:post, /sendChatAction/).to_raise(Net::OpenTimeout)
    Redis::Alfred.set(key, 1, ex: 60)
    expect { described_class.perform_now(conversation.id) }
      .to have_enqueued_job(described_class).with(conversation.id)
  end
end
