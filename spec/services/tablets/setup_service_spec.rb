require 'rails_helper'

RSpec.describe Tablets::SetupService do
  let(:account) { create(:account) }
  let(:main) { create(:agent_bot, account: account, outgoing_url: 'https://gateway.test/webhooks/chatwoot') }
  let(:operator) { create(:user, account: account) }
  let(:telegram) { create(:channel_telegram, account: account).inbox }

  before do
    create(:agent_bot_inbox, inbox: telegram, agent_bot: main)
    create(:inbox_member, inbox: telegram, user: operator)
  end

  it 'creates a ready tablet inbox with the operators and the main bot of Telegram' do
    tablets = described_class.run

    expect(tablets).to be_ready
    expect(tablets.inbox).to have_attributes(channel_type: 'Channel::Api', agent_bot: main, members: [operator])
    expect(tablets.local_bot).to have_attributes(outgoing_url: nil, account: account)
    expect(account.custom_attribute_definitions.pluck(:attribute_key)).to contain_exactly('station_number', 'typed_phone')
  end

  it 'changes nothing on the second run' do
    first = described_class.run

    expect { expect(described_class.run).to eq(first) }.not_to(change { [Inbox.count, AgentBot.count, CustomAttributeDefinition.count] })
  end

  it 'links an inbox created by hand' do
    channel = create(:channel_api, account: account)
    channel.inbox.update!(name: described_class::INBOX)

    expect(described_class.run.inbox).to eq(channel.inbox)
  end
end
