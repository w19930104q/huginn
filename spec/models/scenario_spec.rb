require 'rails_helper'

describe Scenario do
  let(:new_instance) { users(:bob).scenarios.build(:name => "some scenario") }

  it_behaves_like HasGuid

  describe "validations" do
    before do
      expect(new_instance).to be_valid
    end

    it "validates the presence of name" do
      new_instance.name = ''
      expect(new_instance).not_to be_valid
    end

    it "validates the presence of user" do
      new_instance.user = nil
      expect(new_instance).not_to be_valid
    end

    it "validates tag_fg_color is hex color" do
      new_instance.tag_fg_color = '#N07H3X'
      expect(new_instance).not_to be_valid
      new_instance.tag_fg_color = '#BADA55'
      expect(new_instance).to be_valid
    end

    it "allows nil tag_fg_color" do
      new_instance.tag_fg_color = nil
      expect(new_instance).to be_valid
    end

    it "validates tag_bg_color is hex color" do
      new_instance.tag_bg_color = '#N07H3X'
      expect(new_instance).not_to be_valid
      new_instance.tag_bg_color = '#BADA55'
      expect(new_instance).to be_valid
    end

    it "allows nil tag_bg_color" do
      new_instance.tag_bg_color = nil
      expect(new_instance).to be_valid
    end

    it "validates icon is an icon name" do
      new_instance.icon = "x'><script>alert(1)</script>"
      expect(new_instance).not_to be_valid
      new_instance.icon = 'star'
      expect(new_instance).to be_valid
    end

    it "allows nil icon" do
      new_instance.icon = nil
      expect(new_instance).to be_valid
    end

    it "only allows Agents owned by user" do
      new_instance.agent_ids = [agents(:bob_website_agent).id]
      expect(new_instance).to be_valid

      new_instance.agent_ids = [agents(:jane_website_agent).id]
      expect(new_instance).not_to be_valid
    end
  end

  describe "counters" do
    it "maintains a counter cache on user" do
      expect {
        new_instance.save!
      }.to change { users(:bob).reload.scenario_count }.by(1)

      expect {
        new_instance.destroy
      }.to change { users(:bob).reload.scenario_count }.by(-1)
    end
  end

  context '#unique_agents' do
    it "equals agents when no agents are shared" do
      agent_ids        = scenarios(:bob_weather).agents.map(&:id).sort
      unique_agent_ids = scenarios(:bob_weather).send(:unique_agent_ids).sort
      expect(agent_ids).to eq(unique_agent_ids)
    end

    it "includes only agents that are not present in two scnearios" do
      unique_agent_ids = scenarios(:jane_weather).send(:unique_agent_ids)
      expect(unique_agent_ids).to eq([agents(:jane_rain_notifier_agent).id])
    end

    it "returns no agents when all are also used in a different scenario" do
      expect(scenarios(:jane_weather_duplicate).send(:unique_agent_ids)).to eq([])
    end
  end

  context '#destroy_with_mode' do
    it "only destroys the scenario when no mode is passed" do
      expect { scenarios(:jane_weather).destroy_with_mode('') }.not_to change(Agent, :count)
    end

    it "only destroys unique agents when 'unique_agents' is passed" do
      expect { scenarios(:jane_weather).destroy_with_mode('unique_agents') }.to change(Agent, :count).by(-1)
    end

    it "destroys all agents when 'all_agents' is passed" do
      expect { scenarios(:jane_weather).destroy_with_mode('all_agents') }.to change(Agent, :count).by(-2)
    end
  end
 
  context 'scenario sharing' do
    let(:owner) { users(:bob) }
    let(:other_user) { users(:jane) }
    let(:scenario) { scenarios(:bob_weather) }
 
    before do
      scenario.scenario_shares.create!(user: other_user, role: 'viewer')
    end
 
    describe '#shared_with?' do
      it 'returns true for a shared user' do
        expect(scenario.shared_with?(other_user)).to be true
      end
 
      it 'returns false for the owner' do
        expect(scenario.shared_with?(owner)).to be false
      end
 
      it 'returns false for a non-shared user' do
        expect(scenario.shared_with?(User.new(id: 999))).to be false
      end
    end
 
    describe '#role_for' do
      it "returns 'owner' for the scenario owner" do
        expect(scenario.role_for(owner)).to eq('owner')
      end
 
      it 'returns the share role for a shared user' do
        expect(scenario.role_for(other_user)).to eq('viewer')
      end
 
      it 'returns nil for a non-shared user' do
        expect(scenario.role_for(User.new(id: 999))).to be_nil
      end
    end
 
    describe '#editable_by?' do
      it 'returns true for the owner' do
        expect(scenario.editable_by?(owner)).to be true
      end
 
      it 'returns false for a viewer' do
        expect(scenario.editable_by?(other_user)).to be false
      end
 
      it 'returns true for an editor' do
        scenario.scenario_shares.find_by(user: other_user).update!(role: 'editor')
        expect(scenario.editable_by?(other_user)).to be true
      end
    end
 
    describe '#viewable_by?' do
      it 'returns true for the owner' do
        expect(scenario.viewable_by?(owner)).to be true
      end
 
      it 'returns true for a viewer' do
        expect(scenario.viewable_by?(other_user)).to be true
      end
 
      it 'returns false for a non-shared user' do
        expect(scenario.viewable_by?(User.new(id: 999))).to be false
      end
    end
  end
end
