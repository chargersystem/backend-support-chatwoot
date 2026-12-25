class Api::V2::Accounts::StationReportsController < Api::V1::Accounts::BaseController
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
    payload = permitted_params.to_h.merge(format: format, account: Current.account.id)
    SupportGateway.post('/api/station-reports', payload).body
  end

  def permitted_params
    params.permit(:from, :to, :station, :type, :source)
  end
end
