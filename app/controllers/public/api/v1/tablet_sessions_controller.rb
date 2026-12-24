class Public::Api::V1::TabletSessionsController < PublicController
  UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/

  around_action :handle_with_exception
  before_action :authenticate_tablet
  before_action :load_inbox
  before_action :load_session, except: :create

  rescue_from Tablets::Conflict do
    render json: { error: 'Session or operation conflict' }, status: :conflict
  end

  def create
    session = Tablets::SessionService.start(inbox: @inbox, tablet: @local_bot, device: @device, session_id: field(:session_id, UUID))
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

  def authenticate_tablet
    @device = TabletDevice.authenticate(request.headers['X-Tablet-Key'])
    render json: { error: 'Invalid tablet key' }, status: :unauthorized unless @device
  end

  def load_inbox
    tablets = TabletInbox.first
    return render json: { error: 'Tablet support is not configured' }, status: :service_unavailable unless tablets&.ready?

    @inbox = tablets.inbox
    @local_bot = tablets.local_bot
    Current.account = @inbox.account
  end

  def load_session
    contact = @inbox.account.contacts.find_by!(identifier: "tablet:#{field(:id, UUID)}")
    chat = @inbox.conversations.find_by!(identifier: @device.conversation_identifier, contact_id: contact.id)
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
