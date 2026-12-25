module TabletTokenAuth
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
end
