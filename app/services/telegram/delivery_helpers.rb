module Telegram::DeliveryHelpers
  # Telegram resends an update when the webhook answers slowly, sometimes in parallel; the message id is unique per chat.
  # After an error the key is removed, so the job retry can take the update again.
  def once_per_delivery
    key = "TELEGRAM_UPDATE::#{inbox.id}::#{telegram_params_chat_id}::#{telegram_params_message_id}"
    return unless ::Redis::Alfred.set(key, 1, nx: true, ex: 1.day.to_i)

    begin
      yield
    rescue StandardError
      ::Redis::Alfred.delete(key)
      raise
    end
  end
end
