class AgentCleanupExpiredJob < ActiveJob::Base
  queue_as :default

  def perform
    Event.cleanup_expired!
    ControlLink.cleanup_orphaned!
  end
end
