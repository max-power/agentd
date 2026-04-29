class ScheduledTaskDispatchJob < ApplicationJob
  queue_as :default

  def perform
    due = AgentSchedule.due.includes(:agent)
    return if due.empty?

    Rails.logger.info "[ScheduledTaskDispatch] #{due.count} schedule(s) due"

    due.each do |schedule|
      task = schedule.agent.tasks.create!(
        title:        schedule.title,
        instructions: schedule.instructions,
        payload:      schedule.payload.presence || {},
        status:       "pending"
      )

      MemoryInjectJob.perform_later(task.id)

      Rails.event.notify("agent.task.scheduled",
        agent_id:    schedule.agent.id,
        schedule_id: schedule.id,
        task_id:     task.id,
        name:        schedule.name)

      schedule.advance!

      Rails.logger.info "[ScheduledTaskDispatch] Created task #{task.id} for agent #{schedule.agent.handle} (schedule: #{schedule.name})"
    rescue => e
      Rails.logger.error "[ScheduledTaskDispatch] Failed to dispatch schedule #{schedule.id}: #{e.message}"
    end
  end
end
