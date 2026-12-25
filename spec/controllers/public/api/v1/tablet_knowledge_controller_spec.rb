require 'rails_helper'

RSpec.describe 'Public tablet knowledge API', type: :request do
  include_context 'with a tablet session'

  let(:path) { '/public/api/v1/tablet_knowledge' }
  let(:headers) { { 'X-Tablet-Token' => inbox.channel.identifier } }
  let(:gateway_url) { 'http://gateway.test/api/knowledge' }
  let(:etag) { 'W/"current"' }
  let(:files) { { files: [{ name: 'charging.md', content: '### Старт' }] } }

  around do |example|
    with_modified_env(GATEWAY_INTERNAL_URL: 'http://gateway.test', CHATWOOT_WEBHOOK_SECRET: 'webhook-secret') { example.run }
  end

  def signed_request(query = {})
    stub_request(:post, gateway_url).with do |request|
      timestamp = request.headers['X-Chatwoot-Timestamp']
      signature = OpenSSL::HMAC.hexdigest('SHA256', 'webhook-secret', "#{timestamp}.#{request.body}")
      timestamp.present? && request.headers['X-Chatwoot-Signature'] == "sha256=#{signature}" &&
        request.headers['Content-Type'] == 'application/json' && JSON.parse(request.body) == query.stringify_keys
    end
  end

  it 'rejects a missing or wrong token without calling the gateway' do
    gateway = stub_request(:post, gateway_url)
    [{}, { 'X-Tablet-Token' => 'wrong' }].each do |bad|
      get path, headers: bad
      expect(response).to have_http_status(:unauthorized)
    end
    expect(gateway).not_to have_been_requested
  end

  it 'returns the gateway files with an ETag' do
    signed_request.to_return(status: 200, body: files.to_json, headers: { 'ETag' => etag })

    get path, headers: headers

    expect(response).to have_http_status(:success)
    expect(response.media_type).to eq('application/json')
    expect(response.headers['ETag']).to eq(etag)
    expect(response.headers['Access-Control-Expose-Headers']).to include('ETag')
    expect(response.parsed_body).to eq('files' => [{ 'name' => 'charging.md', 'content' => '### Старт' }])
  end

  it 'returns 304 when the gateway confirms the signed version without sending files' do
    signed_request(if_none_match: etag).to_return(status: 204, headers: { 'ETag' => etag })

    get path, headers: headers.merge('If-None-Match' => etag)

    expect(response).to have_http_status(:not_modified)
    expect(response.headers['ETag']).to eq(etag)
    expect(response.body).to be_empty
  end

  it 'returns the new files and ETag for an old version' do
    previous = 'W/"old"'
    signed_request(if_none_match: previous).to_return(status: 200, body: files.to_json, headers: { 'ETag' => etag })

    get path, headers: headers.merge('If-None-Match' => previous)

    expect(response).to have_http_status(:ok)
    expect(response.headers['ETag']).to eq(etag)
    expect(response.parsed_body).to eq(files.deep_stringify_keys)
  end

  { 503 => :service_unavailable, 500 => :bad_gateway }.each do |code, status|
    it "returns #{status} when the gateway responds with #{code}" do
      signed_request.to_return(status: code)

      get path, headers: headers

      expect(response).to have_http_status(status)
    end
  end

  it 'returns 504 when the gateway times out' do
    signed_request.to_timeout

    get path, headers: headers

    expect(response).to have_http_status(:gateway_timeout)
  end

  it 'does not publish files without a version' do
    signed_request.to_return(status: 200, body: files.to_json)

    get path, headers: headers

    expect(response).to have_http_status(:bad_gateway)
  end
end
