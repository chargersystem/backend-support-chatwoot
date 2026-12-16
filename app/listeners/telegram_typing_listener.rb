class TelegramTypingListener < BaseListener
  TTL = 60

  def self.key(conversation_id)
    format(Redis::RedisKeys::TELEGRAM_TYPING, conversation_id: conversation_id)
  end

  def conversation_typing_on(event)
    conversation = event.data[:conversation]
    return unless telegram?(conversation)
    return if ActiveModel::Type::Boolean.new.cast(event.data[:is_private])

    key = self.class.key(conversation.id)
    if Redis::Alfred.set(key, 1, nx: true, ex: TTL)
      Telegram::TypingJob.perform_later(conversation.id)
    else
      Redis::Alfred.expire(key, TTL)
    end
  end

  def conversation_typing_off(event)
    conversation = event.data[:conversation]
    return unless telegram?(conversation)

    Redis::Alfred.delete(self.class.key(conversation.id))
  end

  def message_created(event)
    message = event.data[:message]
    return unless message.outgoing? && !message.private?
    return unless telegram?(message.conversation)

    Redis::Alfred.delete(self.class.key(message.conversation_id))
  end

  private

  def telegram?(conversation)
    conversation.inbox.channel_type == 'Channel::Telegram'
  end
end
