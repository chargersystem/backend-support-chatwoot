require 'rails_helper'

RSpec.describe TabletChannel do
  include_context 'with a tablet session'

  before { stub_connection }

  def connect(after = 0, token: session.socket_token)
    subscribe(token: token, after: after)
  end

  def change
    subscription.send(:sync)
  end

  def reply(content, **)
    create(:message, account: account, inbox: inbox, conversation: chat, message_type: :outgoing, sender: main, content: content, **)
  end

  def received
    transmissions.flat_map { |frame| frame['messages'].pluck('content') }
  end

  it 'sends the missed messages and the mode on connection, then only new ones' do
    session.append(SecureRandom.uuid, 'customer', 'one')
    connect
    expect(subscription).to be_confirmed
    expect(transmissions.sole).to include('mode' => 'local')
    session.escalate('Needs help')
    change
    reply('two')
    change
    change
    expect(received).to eq(%w[one two])
    expect(transmissions.pluck('mode')).to eq(%w[local support_ai support_ai])
  end

  it 'resumes after the given message ID' do
    seen = session.append(SecureRandom.uuid, 'customer', 'one')[:message_id]
    session.append(SecureRandom.uuid, 'local_ai', 'two')
    connect(seen)
    expect(received).to eq(['two'])
  end

  it 'delivers a message that was committed after a newer one' do
    session.escalate('Needs help')
    late = reply('late')
    late.update_column(:private, true) # rubocop:disable Rails/SkipsModelValidations
    reply('newer')
    connect
    late.update_column(:private, false) # rubocop:disable Rails/SkipsModelValidations
    change
    expect(received).to eq(%w[newer late])
  end

  it 'never sends private notes' do
    session.append(SecureRandom.uuid, 'note', 'Diagnostics')
    session.escalate('Summary')
    reply('Operator only', private: true)
    connect
    expect(received).to be_empty
  end

  it 'delivers the farewell after the chat is closed' do
    session.escalate('Needs help')
    connect
    chat.resolved!
    change
    reply('Goodbye')
    change
    expect(transmissions.last).to include('mode' => 'closed')
    expect(received).to eq(['Goodbye'])
  end

  it 'shows nothing of the chat after the next customer starts' do
    connect
    chat.open!
    start_session(SecureRandom.uuid)
    change
    reply('For the previous customer')
    change
    expect(transmissions.last).to eq('mode' => 'closed', 'messages' => [])
    expect(subscription).not_to have_streams
  end

  it 'rejects a wrong token, a revoked tablet and a malformed cursor' do
    token = session.socket_token
    connect(token: 'wrong')
    expect(subscription).to be_rejected
    connect('abc')
    expect(subscription).to be_rejected
    device.destroy!
    connect(token: token)
    expect(subscription).to be_rejected
  end

  it 'is notified about messages and mode changes of tablet chats only' do
    session
    expect { reply('hi') }.to have_broadcasted_to(chat).from_channel(described_class).at_least(:once)
    expect { chat.open! }.to have_broadcasted_to(chat).from_channel(described_class).at_least(:once)
    other = create(:conversation, account: account)
    expect { create(:message, account: account, conversation: other, inbox: other.inbox) }
      .not_to have_broadcasted_to(other).from_channel(described_class)
  end
end
