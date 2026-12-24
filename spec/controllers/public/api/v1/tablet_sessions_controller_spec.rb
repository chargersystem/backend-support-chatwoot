require 'rails_helper'

RSpec.describe 'Public tablet sessions API', type: :request do
  include_context 'with a tablet session'

  let(:headers) { { 'X-Tablet-Token' => inbox.channel.identifier } }
  let(:sessions) { '/public/api/v1/tablet_sessions' }
  let(:path) { "#{sessions}/#{session_id}" }
  let(:start) { { session_id: session_id, station_number: '5119' } }
  let(:message) { { message_id: SecureRandom.uuid, kind: 'customer', content: 'No charge' } }
  let(:handoff) { { summary: 'Needs help' } }

  def call(url, params = {}, with: headers)
    post url, params: params, headers: with, as: :json
    response.parsed_body
  end

  it 'starts a local chat of the given station' do
    body = call(sessions, start)
    expect(body).to include('mode' => 'local', 'socket_token' => be_present)
    expect(chat_of(body)).to have_attributes(custom_attributes: { 'station_number' => '5119' }, additional_attributes: { 'tablet_station' => '5119' })
  end

  it 'rejects a missing or wrong token on every method' do
    call(sessions, start)
    [{}, { 'X-Tablet-Token' => 'wrong' }].each do |bad|
      [[sessions, start], ["#{path}/messages", message], ["#{path}/escalate", handoff], ["#{path}/close", {}]].each do |url, body|
        call(url, body, with: bad)
        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  it 'keeps chats of two tablets of one station apart' do
    first = chat_of(call(sessions, start))
    second = chat_of(call(sessions, start.merge(session_id: SecureRandom.uuid)))
    expect(second).not_to eq(first)
    expect(first.reload).to be_pending
  end

  it 'does not find a chat that was not started' do
    call("#{path}/messages", message)
    expect(response).to have_http_status(:not_found)
  end

  it 'does not accept an agent bot token' do
    call(sessions, start, with: { 'api_access_token' => tablet.access_token.token })
    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns the same chat when the start is repeated' do
    first = call(sessions, start)
    expect(call(sessions, start)).to eq(first)
    call(sessions, start.merge(station_number: '0001'))
    expect(response).to have_http_status(:conflict)
  end

  it 'returns the chat created by the same start sent at the same time' do
    first = call(sessions, start)
    found = Tablets::SessionService.find_chat(inbox, session_id)
    allow(Tablets::SessionService).to receive(:find_chat).and_return(nil, found)
    expect(call(sessions, start)).to eq(first)
  end

  it 'never revives a closed chat' do
    old = chat_of(call(sessions, start))
    call("#{path}/close")
    call("#{path}/messages", message)
    expect(response).to have_http_status(:conflict)
    expect(call(sessions, start)).to include('mode' => 'closed')
    expect(old.reload).to be_resolved
  end

  it 'deduplicates retries and rejects changed content for the same message ID' do
    call(sessions, start)
    first = call("#{path}/messages", message)
    expect(call("#{path}/messages", message)).to eq(first)
    call("#{path}/messages", message.merge(content: 'Different'))
    expect(response).to have_http_status(:conflict)
    expect(inbox.messages.incoming.count).to eq(1)
  end

  it 'hands the chat to the main bot once and silences the local model' do
    chat = chat_of(call(sessions, start))
    first = call("#{path}/escalate", handoff)
    expect(first).to include('mode' => 'support_ai')
    expect(call("#{path}/escalate", handoff)).to eq(first)
    expect(chat.reload.ai_assignee).to eq(main)
    call("#{path}/messages", message.merge(kind: 'local_ai'))
    expect(response).to have_http_status(:conflict)
  end

  it 'rejects malformed input' do
    [{ session_id: '1' }, { station_number: '03 09' }, { station_number: nil }].each do |bad|
      call(sessions, start.merge(bad))
      expect(response).to have_http_status(:unprocessable_entity)
    end
    call(sessions, start)
    call("#{path}/messages", message.merge(content: 'a' * 8001))
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'closes a bot chat but leaves an operator chat open' do
    chat = chat_of(call(sessions, start))
    expect(call("#{path}/close")).to include('mode' => 'closed')
    expect(chat.reload).to be_resolved

    next_id = SecureRandom.uuid
    next_chat = chat_of(call(sessions, start.merge(session_id: next_id)))
    next_chat.open!
    expect(call("#{sessions}/#{next_id}/close")).to include('mode' => 'closed')
    expect(next_chat.reload).to be_open
  end

  def chat_of(body)
    inbox.conversations.find_by!(display_id: body.fetch('conversation_id'))
  end
end
