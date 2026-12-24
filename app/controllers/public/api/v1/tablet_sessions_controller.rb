class Public::Api::V1::TabletSessionsController < PublicController
  STATION = /\A[A-Za-z0-9_-]{1,40}\z/
  UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/

  around_action :handle_with_exception
  before_action :load_inbox
  before_action :load_session, except: :create

  rescue_from Tablets::Conflict do
    render json: { error: 'Session or operation conflict' }, status: :conflict
  end

  def create
    session = Tablets::SessionService.start(inbox: @inbox, tablet: @local_bot, station: field(:station_number, STATION),
                                            session_id: field(:session_id, UUID))
    render json: session.state.merge(socket_token: session.socket_token)
  end

  def messages
    render json: @session.append(field(:message_id, UUID), field(:kind, /\A(customer|local_ai|note)\z/), text(:content))
  end

  def escalate
    render json: @session.escalate(text(:summary))
  end

  def close
    render json: @session.close
  end

  private

  def load_inbox
    tablets = TabletInbox.first
    return render json: { error: 'Tablet support is not configured' }, status: :service_unavailable unless tablets&.ready?

    @inbox = tablets.inbox
    return render json: { error: 'Invalid tablet token' }, status: :unauthorized unless valid_token?

    @local_bot = tablets.local_bot
    Current.account = @inbox.account
  end

  # The token is the identifier of the tablet inbox, administrators see it in the inbox settings.
  def valid_token?
    ActiveSupport::SecurityUtils.secure_compare(request.headers['X-Tablet-Token'].to_s, @inbox.channel.identifier)
  end

  def load_session
    chat = Tablets::SessionService.find_chat(@inbox, field(:id, UUID))
    raise ActiveRecord::RecordNotFound unless chat

    @session = Tablets::SessionService.new(chat, @local_bot)
  end

  def text(key)
    value = field(key, /\S/)
    raise ActionController::ParameterMissing, key if value.length > Tablets::MessageService::MAX_LENGTH

    value
  end

  def field(key, pattern)
    value = params.require(key)
    raise ActionController::ParameterMissing, key unless value.is_a?(String) && value.match?(pattern)

    value
  end
end
