class Public::Api::V1::TabletKnowledgeController < PublicController
  include TabletTokenAuth

  around_action :handle_with_exception
  before_action :load_inbox

  def show
    result = fetch_knowledge
    response.headers['ETag'] = result.headers['etag']
    response.headers['Cache-Control'] = 'no-cache'
    response.headers['Access-Control-Expose-Headers'] = 'ETag'
    return head :not_modified if result.code == 204

    render json: result.body
  rescue SupportGateway::Error => e
    Rails.logger.warn(e.message)
    render json: { error: 'Tablet knowledge unavailable' }, status: e.status
  end

  private

  def fetch_knowledge
    query = { if_none_match: request.headers['If-None-Match'].presence }.compact
    result = SupportGateway.post('/api/knowledge', query)
    raise SupportGateway::Error, 'Missing knowledge ETag' if result.headers['etag'].blank?

    result
  end
end
