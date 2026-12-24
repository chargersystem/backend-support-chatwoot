# == Schema Information
#
# Table name: tablet_inboxes
#
#  id           :bigint           not null, primary key
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  inbox_id     :bigint           not null
#  local_bot_id :bigint           not null
#
# Indexes
#
#  index_tablet_inboxes_on_inbox_id      (inbox_id) UNIQUE
#  index_tablet_inboxes_on_local_bot_id  (local_bot_id)
#
# Foreign Keys
#
#  fk_rails_...  (inbox_id => inboxes.id) ON DELETE => cascade
#  fk_rails_...  (local_bot_id => agent_bots.id)
#
# The inbox of station tablets. The local bot signs replies of the on-device model,
# the active bot of the inbox is the main support bot.
class TabletInbox < ApplicationRecord
  belongs_to :inbox
  belongs_to :local_bot, class_name: 'AgentBot'

  def ready?
    main = inbox.agent_bot
    main&.outgoing_url.present? && main != local_bot && inbox.agent_bot_inbox.active?
  end
end
