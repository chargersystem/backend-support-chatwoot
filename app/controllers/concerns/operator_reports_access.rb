# Requests made by the overview and agents reports, which agents (operators) may open.
module OperatorReportsAccess
  extend ActiveSupport::Concern

  OPERATOR_ACTIONS = %w[agents conversation_traffic].freeze
  OPERATOR_TYPED_ACTIONS = %w[index summary].freeze
  OPERATOR_REPORT_TYPES = %w[account agent inbox].freeze

  private

  def check_authorization
    authorize :report, operator_report? ? :view_operator_reports? : :view?
  end

  def operator_report?
    return true if OPERATOR_ACTIONS.include?(action_name)

    OPERATOR_TYPED_ACTIONS.include?(action_name) && OPERATOR_REPORT_TYPES.include?(params[:type].to_s)
  end
end
