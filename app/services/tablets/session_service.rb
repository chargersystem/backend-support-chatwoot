class Tablets::SessionService
  SOCKET_TOKEN = :tablet_session

  def self.start(inbox:, tablet:, device:, session_id:)
    identifier = "tablet:#{session_id}"
    chat = device.with_lock do
      previous = inbox.conversations.where(identifier: device.conversation_identifier).reorder(id: :desc).first
      next previous if previous && previous.contact.identifier == identifier
      raise Tablets::Conflict if inbox.account.contacts.exists?(identifier: identifier)

      new(previous, tablet).close if previous
      create_chat(inbox, tablet, device, identifier)
    end
    new(chat.reload, tablet)
  rescue ActiveRecord::RecordNotUnique
    raise Tablets::Conflict
  end

  def self.create_chat(inbox, tablet, device, identifier)
    station = device.station_number
    contact = inbox.account.contacts.create!(identifier: identifier, name: "Tablet · #{station}")
    link = inbox.contact_inboxes.create!(contact: contact, source_id: SecureRandom.uuid)
    chat = inbox.conversations.create!(account: inbox.account, contact: contact, contact_inbox: link,
                                       identifier: device.conversation_identifier, custom_attributes: { 'station_number' => station },
                                       additional_attributes: { 'tablet_station' => station })
    # Creation callbacks assign the active inbox bot first.
    chat.update!(ai_assignee: tablet, status: :pending)
    chat
  end
  private_class_method :create_chat

  # The socket gets a token of one session, so the tablet key never reaches socket logs.
  def self.chat_for_socket(token)
    id, device_id = Rails.application.message_verifier(SOCKET_TOKEN).verified(token)
    return unless id && TabletDevice.exists?(device_id)

    Conversation.find_by(id: id, inbox_id: TabletInbox.select(:inbox_id))
  end

  def initialize(chat, tablet)
    @chat = chat
    @tablet = tablet
    @messages = Tablets::MessageService.new(chat, tablet)
  end

  def state
    { conversation_id: @chat.display_id, mode: mode }
  end

  def socket_token
    device_id = @chat.identifier.delete_prefix('tablet_device:').to_i
    Rails.application.message_verifier(SOCKET_TOKEN).generate([@chat.id, device_id])
  end

  def updates(after, seen)
    @chat.with_lock('FOR SHARE') do
      { mode: mode, messages: detached? ? [] : @messages.unseen(after, seen) }
    end
  end

  def detached?
    @chat.additional_attributes['tablet_detached'] == true
  end

  def append(id, kind, content)
    @chat.with_lock do
      raise Tablets::Conflict if detached?

      message = @messages.append(id, kind, content, mode)
      state.merge(message_id: message.id)
    end
  end

  def escalate(summary)
    @chat.with_lock do
      raise Tablets::Conflict if detached?

      note = @messages.handoff_note
      if note
        raise Tablets::Conflict unless note.content == summary

        @messages.redeliver(note) if mode == 'support_ai'
      else
        raise Tablets::Conflict unless mode == 'local'

        note = @messages.write(Tablets::MessageService::HANDOFF, 'note', summary)
        @chat.update!(ai_assignee: @chat.inbox.agent_bot, status: :pending)
      end
      state.merge(note_id: note.id)
    end
  end

  def close
    @chat.with_lock do
      next state if detached?

      @messages.write('tablet:left', 'note', 'Клієнт пішов від планшета.') if @chat.open?
      @chat.additional_attributes = @chat.additional_attributes.merge('tablet_detached' => true)
      @chat.status = :resolved if @chat.pending?
      @chat.save!
      state
    end
  end

  def context
    @chat.with_lock('FOR SHARE') do
      raise Tablets::Conflict unless mode == 'support_ai' && @chat.additional_attributes.key?('tablet_station')

      Tablets::ContextBuilder.new(@chat, @tablet, @messages).build
    end
  end

  def resolve_if_current(incoming_id)
    @chat.with_lock do
      next false unless mode == 'support_ai' && @chat.additional_attributes.key?('tablet_station')
      next false unless @messages.latest_incoming_id == incoming_id

      @chat.update!(status: :resolved)
    end
  end

  private

  def mode
    return 'closed' if detached? || @chat.resolved?
    return 'operator' if @chat.open?
    return 'paused' unless @chat.pending?

    { @tablet => 'local', @chat.inbox.agent_bot => 'support_ai' }.fetch(@chat.ai_assignee, 'paused')
  end
end
