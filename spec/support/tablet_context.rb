RSpec.shared_context 'with a tablet session' do
  let(:account) { create(:account) }
  let(:inbox) { create(:channel_api, account: account).inbox }
  let(:main) { create(:agent_bot, account: account, outgoing_url: 'https://example.test/bot') }
  let(:tablet) { create(:agent_bot, account: account, outgoing_url: nil) }
  let(:session_id) { SecureRandom.uuid }
  let(:session) { start_session(session_id) }
  let(:chat) { inbox.conversations.find_by!(display_id: session.state[:conversation_id]) }

  before do
    create(:agent_bot_inbox, inbox: inbox, agent_bot: main)
    TabletInbox.create!(inbox: inbox, local_bot: tablet)
  end

  def start_session(id)
    Tablets::SessionService.start(inbox: inbox, tablet: tablet, station: '5119', session_id: id)
  end
end
