class Api::V2::Accounts::StationReportsController < Api::V1::Accounts::BaseController
  TIMEOUT_SECONDS = 10

  before_action :check_authorization

  def index
    render json: gateway_report('json')
  end

  def download
    send_data gateway_report('csv'), type: 'text/csv; charset=utf-8', filename: 'station-reports.csv'
  end

  private

  def check_authorization
    authorize :report, :view_operator_reports?
  end

  def gateway_report(format)
    body = permitted_params.to_h.merge(format: format, account: Current.account.id).to_json
    response = HTTParty.post(
      "#{ENV.fetch('GATEWAY_INTERNAL_URL')}/api/station-reports",
      body: body,
      headers: signed_headers(body),
      timeout: TIMEOUT_SECONDS,
      format: :plain
    )
    raise "Station reports request failed with HTTP #{response.code}" unless response.success?

    response.body
  end

  # The same signature as on agent bot webhooks (Webhooks::Trigger).
  def signed_headers(body)
    timestamp = Time.now.to_i.to_s
    signature = OpenSSL::HMAC.hexdigest('SHA256', ENV.fetch('CHATWOOT_WEBHOOK_SECRET'), "#{timestamp}.#{body}")
    {
      'Content-Type' => 'application/json',
      'X-Chatwoot-Timestamp' => timestamp,
      'X-Chatwoot-Signature' => "sha256=#{signature}"
    }
  end

  def permitted_params
    params.permit(:from, :to, :station, :type, :source)
  end
end
