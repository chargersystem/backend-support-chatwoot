# SessionService holds the conversation lock during writes and retries.
class Tablets::MessageService
  HANDOFF = 'tablet:handoff'.freeze
  MAX_LENGTH = 8000

  def initialize(chat, tablet)
    @chat = chat
    @tablet = tablet
  end

  # Excludes by ID instead of moving a cursor: concurrent writers can commit out of ID order.
  def unseen(after, seen)
    rows = public_messages.where('messages.id > ?', after).where.not(id: seen.to_a).reorder(id: :asc)
    rows.preload(attachments: { file_attachment: :blob }).map { |message| public_data(message) }
  end

  def latest_incoming_id
    public_messages.incoming.maximum(:id)
  end

  def append(id, kind, content, mode)
    source = "tablet:#{id}"
    existing = @chat.messages.find_by(source_id: source)
    return repeat(existing, kind, content, mode) if existing
    raise Tablets::Conflict unless mode == 'local' || (kind == 'customer' && %w[support_ai operator].include?(mode))

    write(source, kind, content)
  end

  def handoff_note
    @chat.messages.find_by(source_id: HANDOFF, sender: @tablet, private: true)
  end

  # A timed-out operation may have committed without a delivered bot webhook.
  # Replay only the last unanswered turn. Gateway deduplicates by conversation/message.
  def redeliver(message)
    return if public_messages.exists?(['messages.id > ?', message.id])

    bot = @chat.inbox.agent_bot
    payload = message.webhook_data.merge(event: 'message_created')
    AgentBots::WebhookJob.perform_later(bot.outgoing_url, payload, :agent_bot_webhook,
                                        secret: bot.secret, delivery_id: SecureRandom.uuid)
  end

  def write(source, kind, content)
    incoming = kind == 'customer'
    @chat.messages.create!(account_id: @chat.account_id, inbox_id: @chat.inbox_id, source_id: source,
                           sender: incoming ? @chat.contact : @tablet, message_type: incoming ? :incoming : :outgoing,
                           private: kind == 'note', content: content)
  end

  def public_messages
    @chat.messages.where(private: false, message_type: [:incoming, :outgoing])
  end

  private

  def repeat(existing, kind, content, mode)
    raise Tablets::Conflict unless existing.content == content && message_kind(existing) == kind

    boundary = handoff_note if existing.incoming? && mode == 'support_ai'
    redeliver(existing) if boundary && existing.id > boundary.id
    existing
  end

  def message_kind(message)
    return 'note' if message.private?
    return 'customer' if message.incoming?
    return 'local_ai' if message.sender_type == 'AgentBot' && message.sender_id == @tablet.id

    message.sender_type == 'User' ? 'operator' : 'support_ai'
  end

  def public_data(message)
    client_id = message.source_id&.delete_prefix('tablet:') if message.source_id&.start_with?('tablet:')
    { id: message.id, message_id: client_id, kind: message_kind(message), content: message.content, created_at: message.created_at.to_i,
      attachments: message.attachments.filter_map { |file| file.push_event_data&.slice(:data_url, :file_type) } }
  end
end
