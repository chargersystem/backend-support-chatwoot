require 'rails_helper'

RSpec.describe 'Public tablet sessions API', type: :request do
  include_context 'with a tablet session'

  let(:headers) { { 'X-Tablet-Key' => TabletDevice.issue_key('5119') } }
  let(:sessions) { '/public/api/v1/tablet_sessions' }
  let(:path) { "#{sessions}/#{session_id}" }
  let(:message) { { message_id: SecureRandom.uuid, kind: 'customer', content: 'No charge' } }
  let(:handoff) { { summary: 'Needs help' } }

  def call(url, params = {}, with: headers)
    post url, params: params, headers: with, as: :json
    response.parsed_body
  end

  it 'takes the station from the key, not from the request' do
    body = call(sessions, { session_id: session_id, station_number: '0001' })
    expect(body).to include('mode' => 'local', 'socket_token' => be_present)
    expect(chat_of(body).custom_attributes).to eq('station_number' => '5119')
  end

  it 'rejects missing, unknown, replaced and revoked keys' do
    old = headers
    current = { 'X-Tablet-Key' => TabletDevice.issue_key('5119') }
    [{}, { 'X-Tablet-Key' => 'tab_unknown' }, old].each do |bad|
      call(sessions, { session_id: session_id }, with: bad)
      expect(response).to have_http_status(:unauthorized)
    end
    call(sessions, { session_id: session_id }, with: current)
    expect(response).to have_http_status(:ok)
    device.destroy!
    call("#{path}/messages", message, with: current)
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not let one tablet write to the chat of another' do
    call(sessions, { session_id: session_id })
    %w[5119 5120].each_with_index do |station, index|
      other = { 'X-Tablet-Key' => TabletDevice.issue_key(station, (index + 2).to_s) }
      call("#{path}/messages", message, with: other)
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'does not accept an agent bot token' do
    call(sessions, { session_id: session_id }, with: { 'api_access_token' => tablet.access_token.token })
    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns the same chat when the start is repeated' do
    first = call(sessions, { session_id: session_id })
    expect(call(sessions, { session_id: session_id })).to eq(first)
  end

  it 'closes the previous chat for the next customer and never revives it' do
    old = chat_of(call(sessions, { session_id: session_id }))
    call(sessions, { session_id: SecureRandom.uuid })
    expect(old.reload).to be_resolved
    call("#{path}/messages", message)
    expect(response).to have_http_status(:conflict)
    call(sessions, { session_id: session_id })
    expect(response).to have_http_status(:conflict)
  end

  it 'deduplicates retries and rejects changed content for the same message ID' do
    call(sessions, { session_id: session_id })
    first = call("#{path}/messages", message)
    expect(call("#{path}/messages", message)).to eq(first)
    call("#{path}/messages", message.merge(content: 'Different'))
    expect(response).to have_http_status(:conflict)
    expect(inbox.messages.incoming.count).to eq(1)
  end

  it 'hands the chat to the main bot once and silences the local model' do
    chat = chat_of(call(sessions, { session_id: session_id }))
    first = call("#{path}/escalate", handoff)
    expect(first).to include('mode' => 'support_ai')
    expect(call("#{path}/escalate", handoff)).to eq(first)
    expect(chat.reload.ai_assignee).to eq(main)
    call("#{path}/messages", message.merge(kind: 'local_ai'))
    expect(response).to have_http_status(:conflict)
  end

  it 'rejects malformed input' do
    call(sessions, { session_id: '1' })
    expect(response).to have_http_status(:unprocessable_entity)
    call(sessions, { session_id: session_id })
    call("#{path}/messages", message.merge(content: 'a' * 8001))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'closes a bot chat but leaves an operator chat open' do
    chat = chat_of(call(sessions, { session_id: session_id }))
    expect(call("#{path}/close")).to include('mode' => 'closed')
    expect(chat.reload).to be_resolved

    next_id = SecureRandom.uuid
    next_chat = chat_of(call(sessions, { session_id: next_id }))
    next_chat.open!
    expect(call("#{sessions}/#{next_id}/close")).to include('mode' => 'closed')
    expect(next_chat.reload).to be_open
  end

  def chat_of(body)
    inbox.conversations.find_by!(display_id: body.fetch('conversation_id'))
  end
end
