# Used by the main support bot only. Tablets call Public::Api::V1::TabletSessionsController.
class Api::V1::Accounts::TabletSessionsController < Api::V1::Accounts::BaseController
  before_action :load_session

  rescue_from Tablets::Conflict do
    render json: { error: 'Session or operation conflict' }, status: :conflict
  end

  def context
    render json: @session.context
  end

  def resolve
    id = params.fetch(:incoming_id)
    raise ActionController::ParameterMissing, :incoming_id unless id.nil? || (id.is_a?(Integer) && id.positive?)

    render json: { resolved: @session.resolve_if_current(id) }
  end

  private

  def load_session
    tablets = TabletInbox.find_by!(inbox: Current.account.inboxes)
    inbox = tablets.inbox
    return head :forbidden unless tablets.ready? && @resource == inbox.agent_bot && Current.user == inbox.agent_bot

    chat = inbox.conversations.find_by!(display_id: params[:id])
    @session = Tablets::SessionService.new(chat, tablets.local_bot)
  end
end
