# Tells an open tablet that its chat changed. TabletChannel decides what the tablet may see.
class TabletListener < BaseListener
  def message_created(event)
    notify(event.data[:message].conversation)
  end

  def conversation_updated(event)
    notify(event.data[:conversation])
  end

  private

  def notify(conversation)
    TabletChannel.broadcast_to(conversation, {}) if TabletInbox.exists?(inbox_id: conversation.inbox_id)
  end
end
