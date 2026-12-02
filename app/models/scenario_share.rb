class ScenarioShare < ActiveRecord::Base
  ROLES = %w[viewer editor]

  belongs_to :scenario, inverse_of: :scenario_shares
  belongs_to :user

  validates :role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :scenario_id, message: 'is already shared with this scenario' }
  validate :user_is_not_scenario_owner

  private

  def user_is_not_scenario_owner
    if scenario && user_id == scenario.user_id
      errors.add(:user, 'is the scenario owner')
    end
  end
end
