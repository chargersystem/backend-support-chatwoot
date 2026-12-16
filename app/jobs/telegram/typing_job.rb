class Telegram::TypingJob < ApplicationJob
  queue_as :high

  INTERVAL = 4.seconds

  def perform(conversation_id)
    return unless Redis::Alfred.exists?(TelegramTypingListener.key(conversation_id))

    conversation = Conversation.find_by(id: conversation_id)
    return if conversation.nil? || conversation.inbox.channel_type != 'Channel::Telegram'

    conversation.inbox.channel.send_typing(conversation)
    self.class.set(wait: INTERVAL).perform_later(conversation_id)
  end
end
