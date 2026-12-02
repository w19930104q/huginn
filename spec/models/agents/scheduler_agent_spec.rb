require 'rails_helper'

describe Agents::SchedulerAgent do
  before :all do
    @scheduler = Rufus::Scheduler.new(frequency: 0.01)
    @scheduler.pause
  end

  after :all do
    @scheduler.shutdown(:wait)
  end

  let(:valid_params) {
    {
      name: 'Example',
      options: {
        'action' => 'run',
        'schedule' => '0 * * * *',
        'timezone' => '',
      },
    }
  }

  let(:agent) {
    described_class.create!(valid_params) { |agent|
      agent.user = users(:bob)
    }
  }

  it_behaves_like AgentControllerConcern

  describe "validation" do
    it "should validate schedule" do
      expect(agent).to be_valid

      agent.options.delete('schedule')
      expect(agent).not_to be_valid

      agent.options['schedule'] = nil
      expect(agent).not_to be_valid

      agent.options['schedule'] = ''
      expect(agent).not_to be_valid

      agent.options['schedule'] = '0'
      expect(agent).not_to be_valid

      agent.options['schedule'] = '*/15 * * * * * *'
      expect(agent).not_to be_valid

      agent.options['schedule'] = '*/1 * * * *'
      expect(agent).to be_valid

      agent.options['schedule'] = '*/1 * * *'
      expect(agent).not_to be_valid

      allow(agent).to receive(:second_precision_enabled) { true }
      agent.options['schedule'] = '*/15 * * * * *'
      expect(agent).to be_valid

      allow(agent).to receive(:second_precision_enabled) { false }
      agent.options['schedule'] = '*/10 * * * * *'
      expect(agent).not_to be_valid

      agent.options['schedule'] = '5/30 * * * * *'
      expect(agent).not_to be_valid

      agent.options['schedule'] = '*/15 * * * * *'
      expect(agent).to be_valid

      agent.options['schedule'] = '15,45 * * * * *'
      expect(agent).to be_valid

      agent.options['schedule'] = '0 * * * * *'
      expect(agent).to be_valid
    end
  end

  describe "timezone option" do
    it "validates timezone when provided" do
      agent.options['timezone'] = 'Invalid/Timezone'
      expect(agent).not_to be_valid
      expect(agent.errors[:base]).to include('invalid timezone')
    end

    it "accepts valid timezone" do
      agent.options['timezone'] = 'Asia/Shanghai'
      expect(agent).to be_valid
    end

    it "accepts empty timezone (falls back to user or system)" do
      agent.options['timezone'] = ''
      expect(agent).to be_valid
    end
  end

  describe "#effective_timezone" do
    it "returns option timezone when set" do
      agent.options['timezone'] = 'Asia/Tokyo'
      expect(agent.effective_timezone).to eq('Asia/Tokyo')
    end

    it "falls back to user timezone when option is blank" do
      agent.options['timezone'] = ''
      expect(agent.user.timezone).to eq('Pacific Time (US & Canada)')
      expect(agent.effective_timezone).to eq('Pacific Time (US & Canada)')
    end

    it "falls back to Time.zone when both option and user timezone are default" do
      agent.options['timezone'] = ''
      agent.user.update!(timezone: 'UTC')
      expect(agent.effective_timezone).to eq(Time.zone.name)
    end
  end

  describe "#control! with cron_time dedup" do
    let(:target_agent) {
      Agents::ManualEventAgent.new(name: 'Target', schedule: 'never').tap { |a|
        a.user = users(:bob)
        a.save!
      }
    }

    before do
      agent.control_target_ids = [target_agent.id]
    end

    it "executes when cron_time is new" do
      expect(agent).to receive(:super).with(no_args)
      agent.control!(Time.now)
      expect(agent.memory['executed_cron_times']).not_to be_empty
    end

    it "skips duplicate cron_time" do
      dup_time = Time.now
      agent.control!(dup_time)
      executed_after_first = agent.memory['executed_cron_times'].dup

      expect(agent).not_to receive(:super)
      agent.control!(dup_time)
      expect(agent.memory['executed_cron_times']).to eq(executed_after_first)
    end

    it "allows different cron_time" do
      agent.control!(Time.now - 3600)
      expect(agent).to receive(:super).with(no_args)
      agent.control!(Time.now)
    end

    it "caps executed_cron_times at MAX_EXECUTED_CRON_TIMES" do
      stub_const("Agents::SchedulerAgent::MAX_EXECUTED_CRON_TIMES", 3)
      t1 = Time.now
      t2 = t1 + 60
      t3 = t2 + 60
      t4 = t3 + 60

      agent.control!(t1)
      agent.control!(t2)
      agent.control!(t3)
      agent.control!(t4)

      times = agent.memory['executed_cron_times']
      expect(times.length).to eq(3)
      expect(times).to include(t2.to_i.to_s)
      expect(times).to include(t3.to_i.to_s)
      expect(times).to include(t4.to_i.to_s)
      expect(times).not_to include(t1.to_i.to_s)
    end
  end

  describe "#missed_executions_since" do
    it "returns empty when no executions were missed" do
      now = Time.now
      missed = agent.missed_executions_since(now - 60)
      expect(missed).to be_empty
    end

    it "detects missed hourly executions during pause" do
      agent.options['schedule'] = '0 * * * *'
      agent.options['timezone'] = 'UTC'

      now = Time.now.utc
      three_hours_ago = now - 3 * 3600

      missed = agent.missed_executions_since(three_hours_ago)
      expect(missed.length).to be >= 1
      expect(missed.length).to be <= 3
      missed.each do |t|
        expect(t.min).to eq(0)
        expect(t.sec).to eq(0)
      end
    end

    it "respects already-executed times when listing missed" do
      agent.options['schedule'] = '0 * * * *'
      agent.options['timezone'] = 'UTC'

      tz = ActiveSupport::TimeZone.new('UTC')
      now = Time.now.in_time_zone(tz)
      four_hours_ago = now - 4 * 3600

      # Simulate one execution at two_hours_ago
      two_hours_ago = now - 2 * 3600
      agent.control!(two_hours_ago)

      missed = agent.missed_executions_since(four_hours_ago)
      # The two_hours_ago slot should not appear in missed
      missed_ints = missed.map { |t| t.to_i }
      expect(missed_ints).not_to include(two_hours_ago.to_i)
    end
  end

  describe "two timezone pause/resume scenario" do
    it "correctly handles pause and resume without duplicating executions across timezones" do
      # Agent in Asia/Shanghai (UTC+8, no DST)
      agent.options['timezone'] = 'Asia/Shanghai'
      agent.options['schedule'] = '*/5 * * * *'
      agent.save!

      cst = ActiveSupport::TimeZone.new('Asia/Shanghai')

      # Simulate running at T0
      t0 = cst.parse('2026-11-15 10:00:00')
      agent.control!(t0)
      expect(agent.memory['executed_cron_times']).to include(t0.to_i.to_s)

      # Simulate running at T0+5min
      t1 = cst.parse('2026-11-15 10:05:00')
      agent.control!(t1)
      expect(agent.memory['executed_cron_times']).to include(t1.to_i.to_s)

      # Pause: disable the agent
      agent.disable!

      # Time passes while paused (T1+5min)
      t2 = cst.parse('2026-11-15 10:10:00')

      # Resume: re-enable
      agent.update!(disabled: false)

      # Check missed executions (t2 should be missed)
      missed = agent.missed_executions_since(t1)
      expect(missed.length).to be >= 1

      # Now run at t2 (catch-up or next schedule)
      agent.control!(t2)
      expect(agent.memory['executed_cron_times']).to include(t2.to_i.to_s)

      # Attempt duplicate at t2 — should be skipped
      executed_before = agent.memory['executed_cron_times'].dup
      agent.control!(t2)
      expect(agent.memory['executed_cron_times']).to eq(executed_before)

      # Run at next expected time T3
      t3 = cst.parse('2026-11-15 10:15:00')
      agent.control!(t3)
      expect(agent.memory['executed_cron_times']).to include(t3.to_i.to_s)
    end

    it "prevents duplicate execution when same logical time arises in two timezones" do
      # Schedule in America/New_York which has DST
      agent.options['timezone'] = 'America/New_York'
      agent.options['schedule'] = '30 1 * * *'
      agent.save!

      eastern = ActiveSupport::TimeZone.new('America/New_York')

      # On DST fall-back day (Nov 1, 2026), 1:30 AM happens twice:
      # once at 1:30 AM EDT and once at 1:30 AM EST
      # Both are distinct UTC times but same wall-clock time

      # First occurrence: 1:30 AM EDT (UTC-4)
      first_occurrence = eastern.parse('2026-11-01 01:30:00')
      first_occurrence = eastern.local_to_utc(first_occurrence) { |t| t } # EDT

      # Second occurrence: 1:30 AM EST (UTC-5)
      second_occurrence = eastern.parse('2026-11-01 01:30:00') + 3600

      # Execute at first occurrence
      agent.control!(first_occurrence)
      first_key = first_occurrence.to_i.to_s
      expect(agent.memory['executed_cron_times']).to include(first_key)

      # Attempt to execute at second occurrence (different UTC time but same wall clock)
      second_key = second_occurrence.to_i.to_s
      expect(first_key).not_to eq(second_key)

      # Second occurrence should still execute because it's a different Unix time
      agent.control!(second_occurrence)
      expect(agent.memory['executed_cron_times']).to include(second_key)

      # But duplicating second_occurrence should be blocked
      executed_after = agent.memory['executed_cron_times'].dup
      agent.control!(second_occurrence)
      expect(agent.memory['executed_cron_times']).to eq(executed_after)
    end
  end

  describe "next run determined by account timezone" do
    it "uses user timezone when agent option is blank" do
      agent.options['timezone'] = ''
      agent.user.update!(timezone: 'Asia/Shanghai')
      agent.save!

      expect(agent.effective_timezone).to eq('Asia/Shanghai')
    end

    it "prefers agent option timezone over user timezone" do
      agent.options['timezone'] = 'Europe/London'
      agent.user.update!(timezone: 'Asia/Shanghai')
      agent.save!

      expect(agent.effective_timezone).to eq('Europe/London')
    end
  end

  describe "save" do
    it "should delete memory['scheduled_at'] and memory['executed_cron_times'] if options is changed" do
      time = Time.now.to_i

      agent.memory['scheduled_at'] = time
      agent.memory['executed_cron_times'] = [time.to_s]
      agent.save
      expect(agent.memory['scheduled_at']).to eq(time)
      expect(agent.memory['executed_cron_times']).to eq([time.to_s])

      agent.memory['scheduled_at'] = time
      agent.memory['executed_cron_times'] = [time.to_s]
      # Currently agent.options[]= is not detected
      agent.options = {
        'action' => 'run',
        'schedule' => '*/5 * * * *',
        'timezone' => '',
      }
      agent.save
      expect(agent.memory['scheduled_at']).to be_nil
      expect(agent.memory['executed_cron_times']).to be_nil
    end
  end
end
