require 'rails_helper'

describe ControlLink do
  describe ".cleanup_orphaned!" do
    let(:user) { users(:bob) }

    it "deletes control_links where controller no longer exists" do
      controller = agents(:bob_website_agent)
      control_target = agents(:bob_weather_agent)
      link = ControlLink.create!(controller: controller, control_target: control_target)

      expect(ControlLink.count).to eq(1)
      controller.destroy
      expect(ControlLink.count).to eq(0)
    end

    it "deletes control_links where control_target no longer exists" do
      controller = agents(:bob_website_agent)
      control_target = agents(:bob_weather_agent)
      link = ControlLink.create!(controller: controller, control_target: control_target)

      expect(ControlLink.count).to eq(1)
      control_target.destroy
      expect(ControlLink.count).to eq(0)
    end

    it "cleans up orphaned control_links where both sides are gone" do
      controller = agents(:bob_website_agent)
      control_target = agents(:bob_manual_event_agent)
      link = ControlLink.create!(controller: controller, control_target: control_target)

      controller_id = controller.id
      control_target_id = control_target.id

      # Simulate orphaned records by deleting only the agents via SQL
      Agent.delete(controller_id)
      Agent.delete(control_target_id)

      expect(ControlLink.count).to eq(1)
      deleted = ControlLink.cleanup_orphaned!
      expect(deleted).to eq(1)
      expect(ControlLink.count).to eq(0)
    end

    it "returns 0 when there are no orphaned control_links" do
      expect(ControlLink.cleanup_orphaned!).to eq(0)
    end

    it "preserves valid control_links" do
      controller = agents(:bob_website_agent)
      control_target = agents(:bob_weather_agent)
      ControlLink.create!(controller: controller, control_target: control_target)

      expect(ControlLink.count).to eq(1)
      ControlLink.cleanup_orphaned!
      expect(ControlLink.count).to eq(1)
    end
  end
end
