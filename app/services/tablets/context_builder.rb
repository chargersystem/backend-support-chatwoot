class Tablets::ContextBuilder
  MAX_MESSAGES = 28
  MAX_NOTES = 5
  NOTE_LENGTH = 1024

  def initialize(chat, tablet, messages)
    @chat = chat
    @tablet = tablet
    @messages = messages
  end

  def build
    {
      conversation_id: @chat.display_id, inbox_id: @chat.inbox_id, contact_id: @chat.contact_id,
      station_number: @chat.additional_attributes.fetch('tablet_station'),
      incoming_id: @messages.latest_incoming_id, handoff_id: @messages.handoff_note&.id,
      messages: transcript, notes: notes
    }
  end

  private

  def transcript
    rows = @messages.public_messages.where.not(content: [nil, '']).reorder(id: :desc).limit(MAX_MESSAGES)
    rows.map do |message|
      { id: message.id, role: message.incoming? ? 'user' : 'assistant', content: message.content.first(Tablets::MessageService::MAX_LENGTH) }
    end
  end

  def notes
    rows = @chat.messages.where(sender: @tablet, private: true).reorder(id: :desc).limit(MAX_NOTES).pluck(:content)
    rows.reverse.filter_map { |note| note.presence&.first(NOTE_LENGTH) }
  end
end
