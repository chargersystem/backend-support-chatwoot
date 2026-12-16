require 'rails_helper'

describe TelegramTypingListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:telegram_channel) { create(:channel_telegram, account: account) }
  let(:telegram_inbox) { create(:inbox, channel: telegram_channel, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: telegram_inbox) }
  let(:user) { create(:user, account: account) }
  let(:key) { described_class.key(conversation.id) }

  before { Redis::Alfred.delete(key) }

  def typing_event(name, is_private: false, target: conversation)
    Events::Base.new(name, Time.zone.now, conversation: target, user: user, is_private: is_private)
  end

  describe '#conversation_typing_on' do
    it 'starts the typing loop once for a Telegram conversation' do
      expect(Telegram::TypingJob).to receive(:perform_later).with(conversation.id).once
      listener.conversation_typing_on(typing_event('conversation.typing_on'))
      listener.conversation_typing_on(typing_event('conversation.typing_on'))
      expect(Redis::Alfred.exists?(key)).to be true
    end

    it 'ignores private notes' do
      expect(Telegram::TypingJob).not_to receive(:perform_later)
      listener.conversation_typing_on(typing_event('conversation.typing_on', is_private: 'true'))
      expect(Redis::Alfred.exists?(key)).to be false
    end

    it 'ignores other channels' do
      other = create(:conversation, account: account)
      expect(Telegram::TypingJob).not_to receive(:perform_later)
      listener.conversation_typing_on(typing_event('conversation.typing_on', target: other))
    end
  end

  describe '#conversation_typing_off' do
    it 'stops the typing loop' do
      Redis::Alfred.set(key, 1, ex: 60)
      listener.conversation_typing_off(typing_event('conversation.typing_off'))
      expect(Redis::Alfred.exists?(key)).to be false
    end
  end

  describe '#message_created' do
    before { Redis::Alfred.set(key, 1, ex: 60) }

    def message_event(message_type, is_private: false)
      message = create(:message, message_type: message_type, private: is_private,
                                 account: account, inbox: telegram_inbox, conversation: conversation)
      Events::Base.new('message.created', Time.zone.now, message: message)
    end

    it 'stops the typing loop on an outgoing reply' do
      listener.message_created(message_event('outgoing'))
      expect(Redis::Alfred.exists?(key)).to be false
    end

    it 'keeps the typing loop on a private note' do
      listener.message_created(message_event('outgoing', is_private: true))
      expect(Redis::Alfred.exists?(key)).to be true
    end

    it 'keeps the typing loop on an incoming message' do
      listener.message_created(message_event('incoming'))
      expect(Redis::Alfred.exists?(key)).to be true
    end
  end
end
