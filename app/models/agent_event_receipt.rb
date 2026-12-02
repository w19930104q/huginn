class AgentEventReceipt < ActiveRecord::Base
  belongs_to :agent
  belongs_to :event

  validates :agent_id, uniqueness: { scope: :event_id }

  # Record that an agent has successfully processed an event.
  # Returns true if newly recorded, false if already existed.
  def self.record!(agent_id, event_id)
    create!(agent_id: agent_id, event_id: event_id)
    true
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    false
  end

  # Bulk record receipts, skipping duplicates silently.
  def self.record_batch(agent_id, event_ids)
    now = Time.zone.now
    records = event_ids.map { |eid| { agent_id: agent_id, event_id: eid, created_at: now, updated_at: now } }
    return if records.empty?

    insert_all(records, unique_by: %i[agent_id event_id])
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    event_ids.each { |eid| record!(agent_id, eid) }
  end

  # Return event_ids from the given list that have NOT yet been received by the agent.
  def self.pending_event_ids(agent_id, event_ids)
    return [] if event_ids.empty?

    already = where(agent_id: agent_id, event_id: event_ids).pluck(:event_id)
    event_ids - already
  end
end
