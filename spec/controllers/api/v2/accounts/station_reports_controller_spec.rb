require 'rails_helper'

RSpec.describe 'Api::V2::Accounts::StationReports', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:path) { "/api/v2/accounts/#{account.id}/station_reports" }
  let(:gateway_url) { 'http://gateway.test/api/station-reports' }
  let(:secret) { 'webhook-secret' }

  around do |example|
    with_modified_env(GATEWAY_INTERNAL_URL: 'http://gateway.test', CHATWOOT_WEBHOOK_SECRET: secret) { example.run }
  end

  it 'rejects a request without a signed-in user' do
    get path, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'lets an agent see the gateway rows' do
    stub_request(:post, gateway_url).to_return(status: 200, body: '[]', headers: { 'Content-Type' => 'application/json' })

    get path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'returns the gateway rows for a signed request with the filters and the account' do
    rows = [{ station: '4930', conversation_id: 42 }]
    gateway = stub_request(:post, gateway_url).with do |request|
      timestamp = request.headers['X-Chatwoot-Timestamp']
      signature = OpenSSL::HMAC.hexdigest('SHA256', secret, "#{timestamp}.#{request.body}")
      request.headers['X-Chatwoot-Signature'] == "sha256=#{signature}" &&
        JSON.parse(request.body) == { 'station' => '49', 'format' => 'json', 'account' => account.id }
    end
    gateway.to_return(status: 200, body: rows.to_json)

    get path, params: { station: '49', unknown: 'x' }, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to eq([{ 'station' => '4930', 'conversation_id' => 42 }])
  end

  it 'fails when the gateway refuses the request' do
    stub_request(:post, gateway_url).to_return(status: 401)

    get path, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:internal_server_error)
  end

  it 'downloads the CSV' do
    stub_request(:post, gateway_url).with(body: hash_including('format' => 'csv')).to_return(status: 200, body: '"Станція"')

    get "#{path}/download", headers: admin.create_new_auth_token

    expect(response.media_type).to eq('text/csv')
    expect(response.body.force_encoding('UTF-8')).to eq('"Станція"')
  end
end
