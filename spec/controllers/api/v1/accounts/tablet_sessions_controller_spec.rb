require 'rails_helper'

RSpec.describe 'Tablet context for the main bot', type: :request do
  include_context 'with a tablet session'

  let(:headers) { { 'api_access_token' => main.access_token.token } }
  let(:conversation) { "/api/v1/accounts/#{account.id}/conversations/#{chat.display_id}" }

  def customer(content = 'No charge')
    session.append(SecureRandom.uuid, 'customer', content)[:message_id]
  end

  it 'gives the main bot the notes and refuses the local bot' do
    session.append(SecureRandom.uuid, 'note', 'Diagnostics')
    session.escalate('Needs help')
    get "#{conversation}/tablet_context", headers: headers, as: :json
    expect(response.parsed_body).to include('notes' => ['Diagnostics', 'Needs help'], 'station_number' => '5119')
    get "#{conversation}/tablet_context", headers: { 'api_access_token' => tablet.access_token.token }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'has no context while the local model leads' do
    get "#{conversation}/tablet_context", headers: headers, as: :json
    expect(response).to have_http_status(:conflict)
  end

  it 'resolves only the latest customer turn' do
    session.escalate('Needs help')
    latest = customer
    post "#{conversation}/tablet_resolve", params: { incoming_id: nil }, headers: headers, as: :json
    expect(response.parsed_body.fetch('resolved')).to be(false)
    post "#{conversation}/tablet_resolve", params: { incoming_id: latest }, headers: headers, as: :json
    expect(response.parsed_body.fetch('resolved')).to be(true)
    expect(chat.reload).to be_resolved
  end

  it 'ignores local webhook failures even when delivery finishes after the handoff' do
    customer
    trigger = Webhooks::Trigger.new(main.outgoing_url, chat.messages.incoming.sole.webhook_data.merge(event: 'message_created'), :agent_bot_webhook)
    trigger.handle_failure(StandardError.new('offline'))
    expect(chat.reload.ai_assignee).to eq(tablet)
    session.escalate('Needs help')
    trigger.handle_failure(StandardError.new('delayed'))
    expect(chat.reload).to be_pending
    expect(chat.ai_assignee).to eq(main)
  end

  it 'releases the chat to operators when the main bot fails' do
    session.escalate('Needs help')
    latest = customer
    payload = chat.messages.incoming.sole.webhook_data.merge(event: 'message_created')
    Webhooks::Trigger.new(main.outgoing_url, payload, :agent_bot_webhook).handle_failure(StandardError.new('offline'))
    expect(chat.reload).to be_open
    post "#{conversation}/tablet_resolve", params: { incoming_id: latest }, headers: headers, as: :json
    expect(response.parsed_body.fetch('resolved')).to be(false)
  end
end
