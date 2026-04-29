class MemoryArchiveJob < ApplicationJob
  queue_as :default

  def perform(task_id)
    task  = Task.find_by(id: task_id)
    return unless task&.status == "done"

    agent = task.agent
    return unless agent

    result_excerpt = build_result_excerpt(task.result)
    content = [
      "Completed task: \"#{task.title}\".",
      task.instructions.present? ? "Instructions: #{task.instructions.first(300).strip}." : nil,
      result_excerpt.present?    ? "Result: #{result_excerpt}."                           : nil
    ].compact.join(" ")

    return if content.length < 20  # nothing meaningful to store

    embedding = EmbeddingService.embed(content)
    memory = agent.agent_memories.create!(
      content:   content,
      key:       "tasks",
      metadata:  { task_id: task.id, auto_archived: true },
      embedding: embedding
    )

    MemoryTaggingJob.perform_later(memory.id)

    Rails.logger.info "[MemoryArchiveJob] task=#{task.id} memory=#{memory.id} agent=#{agent.handle}"
  rescue => e
    Rails.logger.error "[MemoryArchiveJob] task=#{task_id}: #{e.message}"
  end

  private

  def build_result_excerpt(result)
    return nil unless result.is_a?(Hash)

    # Common result shapes
    if result["summary"].present?
      result["summary"].to_s.first(300)
    elsif result["output"].present?
      result["output"].to_s.first(300)
    elsif result["response"].present?
      result["response"].to_s.first(300)
    elsif result["error"].present?
      nil  # failed task — not worth storing
    else
      result.to_json.first(300)
    end
  end
end
