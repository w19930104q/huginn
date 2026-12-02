class AgentReceiveJob < ActiveJob::Base
  # Given an Agent id and an array of Event ids, load the Agent, call #receive on it with the Event objects, and then
  # save it with an updated `last_receive_at` timestamp.
  def perform(agent_id, event_ids)
    Agent.with_execution_lock(agent_id) do |agent|
      next if agent.unavailable?

      # Filter out events that already have receipts (de-duplication guard)
      pending_ids = AgentEventReceipt.pending_event_ids(agent_id, event_ids)
      next if pending_ids.empty?

      events = Event.where(:id => pending_ids).order(:id)
      agent.receive(events)

      # Record receipts to guarantee one valid execution chain per (agent, event)
      AgentEventReceipt.record_batch(agent_id, pending_ids)

      # Advance last_checked_event_id past successfully processed events
      max_event_id = pending_ids.max
      agent.update_columns(last_checked_event_id: max_event_id, last_receive_at: Time.now)
    rescue => e
      agent.error "Exception during receive. #{e.message}: #{e.backtrace.join("\n")}"
      raise
    end
  end
end
