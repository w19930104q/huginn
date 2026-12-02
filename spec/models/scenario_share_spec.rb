require 'rails_helper'

describe ScenarioShare do
  let(:owner) { users(:bob) }
  let(:other_user) { users(:jane) }
  let(:scenario) { scenarios(:bob_weather) }

  describe 'validations' do
    it 'is valid with valid attributes' do
      share = scenario.scenario_shares.build(user: other_user, role: 'viewer')
      expect(share).to be_valid
      expect(share.role).to eq('viewer')
    end

    it 'is valid with editor role' do
      share = scenario.scenario_shares.build(user: other_user, role: 'editor')
      expect(share).to be_valid
    end

    it 'is invalid with an unknown role' do
      share = scenario.scenario_shares.build(user: other_user, role: 'admin')
      expect(share).not_to be_valid
      expect(share.errors[:role]).to be_present
    end

    it 'is invalid when sharing with the scenario owner' do
      share = scenario.scenario_shares.build(user: owner, role: 'viewer')
      expect(share).not_to be_valid
      expect(share.errors[:user]).to be_present
    end

    it 'is invalid when sharing with the same user twice' do
      scenario.scenario_shares.create!(user: other_user, role: 'viewer')
      duplicate = scenario.scenario_shares.build(user: other_user, role: 'editor')
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:user_id]).to be_present
    end
  end

  describe 'associations' do
    it 'belongs to a scenario' do
      share = ScenarioShare.new(scenario: scenario, user: other_user)
      expect(share.scenario).to eq(scenario)
    end

    it 'belongs to a user' do
      share = ScenarioShare.new(scenario: scenario, user: other_user)
      expect(share.user).to eq(other_user)
    end
  end
end
