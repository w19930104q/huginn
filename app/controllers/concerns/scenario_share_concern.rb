module ScenarioShareConcern
  extend ActiveSupport::Concern

  included do
    helper_method :current_scenario, :scenario_owner?, :scenario_editor?, :scenario_viewer?
  end

  private

  def find_scenario_for_shared_access
    @scenario = Scenario.find_by(id: params[:id] || params[:scenario_id])
    return unless @scenario
    return if @scenario.user_id == current_user.id

    share = @scenario.scenario_shares.find_by(user_id: current_user.id)
    unless share
      raise ActiveRecord::RecordNotFound, "Scenario not found"
    end
    @scenario
  end

  def find_scenario_with_shared_access!
    @scenario = find_scenario_for_shared_access
    raise ActiveRecord::RecordNotFound unless @scenario
    @scenario
  end

  def require_scenario_edit_access!
    find_scenario_with_shared_access!
    return if @scenario.user_id == current_user.id

    unless @scenario.scenario_shares.exists?(user_id: current_user.id, role: 'editor')
      raise ActiveRecord::RecordNotFound, "Scenario not found"
    end
    true
  end

  def scenario_owner?(scenario = @scenario)
    scenario && scenario.user_id == current_user.id
  end

  def scenario_editor?(scenario = @scenario)
    scenario && scenario.scenario_shares.exists?(user_id: current_user.id, role: 'editor')
  end

  def scenario_viewer?(scenario = @scenario)
    scenario && scenario.scenario_shares.exists?(user_id: current_user.id)
  end

  def current_scenario
    @scenario
  end
end
