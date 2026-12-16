class ReportPolicy < ApplicationPolicy
  def view?
    @account_user.administrator?
  end

  # Overview, agents and station problems reports are also open to agents (operators).
  def view_operator_reports?
    view? || @account_user.agent?
  end
end

ReportPolicy.prepend_mod_with('ReportPolicy')
