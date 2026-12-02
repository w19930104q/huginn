class AgentPropagateJob < ActiveJob::Base
  queue_as :propagation

  # Maximum time (in minutes) a propagation job can be locked before considered stale.
  # Jobs stuck longer than this will be cleaned up and a new propagation allowed.
  PROPAGATION_STALE_TIMEOUT = Integer(ENV['PROPAGATION_STALE_TIMEOUT'].presence || 5)

  def perform
    Agent.receive!
  end

  def self.can_enqueue?
    case queue_adapter.class.name # not using class since it would load adapter dependent gems
    when 'ActiveJob::QueueAdapters::DelayedJobAdapter'
      # Clean up stale locked propagation jobs before checking
      stale_threshold = PROPAGATION_STALE_TIMEOUT.minutes.ago
      Delayed::Job.where(queue: 'propagation')
        .where(failed_at: nil)
        .where('locked_at IS NOT NULL AND locked_at < ?', stale_threshold)
        .update_all(locked_by: nil, locked_at: nil)

      Delayed::Job.where(failed_at: nil, queue: 'propagation').count == 0
    when 'ActiveJob::QueueAdapters::ResqueAdapter'
      return Resque.size('propagation') == 0 &&
             Resque.workers.select { |w| w.job && w.job['queue'] && w.job['queue']['propagation'] }.count == 0
    when 'ActiveJob::QueueAdapters::TestAdapter'
      return queue_adapter.enqueued_jobs.none? { |job|
        (job[:job] || job['job']) == self &&
          [job[:queue], job['queue'], job[:queue_name], job['queue_name']].compact.any? { |queue| queue.to_s == queue_name }
      }
    else
      raise NotImplementedError, "unsupported adapter: #{queue_adapter}"
    end
  end

end
