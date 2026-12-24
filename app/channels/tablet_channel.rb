# Sends a tablet everything it has not seen yet: on subscription, then on every change.
class TabletChannel < ApplicationCable::Channel
  # Covers a change that lands before Redis confirms the stream.
  periodically :sync, every: 15.seconds

  def subscribed
    @after = Integer(params[:after] || 0, exception: false)
    chat = Tablets::SessionService.chat_for_socket(params[:token])
    return reject unless chat && @after

    @session = Tablets::SessionService.new(chat, TabletInbox.find_by!(inbox_id: chat.inbox_id).local_bot)
    @sent = Set.new
    @lock = Mutex.new
    stream_for(chat) { sync }
    sync
  end

  private

  def sync
    return unless @session

    @lock.synchronize { send_update unless @finished }
  end

  def send_update
    update = @session.updates(@after, @sent)
    return if update[:messages].empty? && update[:mode] == @mode

    transmit(update)
    @mode = update[:mode]
    @sent.merge(update[:messages].pluck(:id))
    finish if @session.detached?
  rescue ActiveRecord::RecordNotFound
    transmit({ mode: 'closed', messages: [] })
    finish
  end

  def finish
    @finished = true
    stop_all_streams
  end
end
