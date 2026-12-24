# Creates everything tablets need next to the Telegram inbox. Safe to run again.
class Tablets::SetupService
  INBOX = 'Планшети станцій'.freeze
  LOCAL_BOT = 'AI на планшеті'.freeze
  ATTRIBUTES = [
    ['station_number', 'Станція', :conversation_attribute],
    ['typed_phone', 'Телефон зі слів клієнта', :contact_attribute]
  ].freeze

  def self.run
    TabletInbox.first || new.run
  end

  def initialize
    @telegram = Inbox.joins(:agent_bot_inbox).find_by!(channel_type: 'Channel::Telegram')
    @account = @telegram.account
  end

  def run
    ActiveRecord::Base.transaction do
      ATTRIBUTES.each { |attribute| create_attribute(*attribute) }
      local_bot = @account.agent_bots.find_or_create_by!(name: LOCAL_BOT)
      TabletInbox.create!(inbox: existing_inbox || create_inbox, local_bot: local_bot)
    end
  end

  private

  def existing_inbox
    @account.inboxes.find_by(name: INBOX, channel_type: 'Channel::Api')
  end

  def create_inbox
    channel = Channel::Api.create!(account: @account, hmac_mandatory: true)
    inbox = @account.inboxes.create!(name: INBOX, channel: channel)
    inbox.add_members(@telegram.member_ids)
    AgentBotInbox.create!(inbox: inbox, agent_bot: @telegram.agent_bot)
    policy = @telegram.assignment_policy
    InboxAssignmentPolicy.create!(inbox: inbox, assignment_policy: policy) if policy
    inbox
  end

  def create_attribute(key, name, model)
    @account.custom_attribute_definitions.find_or_create_by!(attribute_key: key, attribute_model: model) do |definition|
      definition.attribute_display_name = name
      definition.attribute_display_type = :text
    end
  end
end
