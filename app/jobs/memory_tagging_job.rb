# Async job that runs after a memory is stored.
# Calls MemoryTaggerService to extract emotions, flags, and arc_subject,
# then updates the memory's salience and links it to a MemoryArc.
class MemoryTaggingJob < ApplicationJob
  queue_as :default

  def perform(memory_id)
    memory = AgentMemory.find_by(id: memory_id)
    return unless memory
    return if memory.archived?

    tags        = MemoryTaggerService.tag(memory.content)
    emotions    = Array(tags["emotions"]) & AgentMemory::EMOTIONS
    flags       = Array(tags["flags"])    & AgentMemory::FLAGS
    arc_subject = tags["arc_subject"].presence

    salience = AgentMemory.initial_salience(flags: flags, emotions: emotions)
    updates  = { emotions: emotions, flags: flags, salience: salience }

    if arc_subject
      arc = MemoryArc.find_or_create_by!(agent_id: memory.agent_id, subject: arc_subject) do |a|
        a.salience        = 0.5
        a.last_updated_at = Time.current
      end

      if emotions.any?
        new_emotions = (arc.emotions + emotions).last(20)
        new_salience = [ arc.salience + 0.05, 1.0 ].min
        arc.update_columns(
          emotions:        new_emotions,
          salience:        new_salience,
          last_updated_at: Time.current
        )
      end

      updates[:arc_id] = arc.id
    end

    memory.update_columns(updates)

    Rails.logger.info "[MemoryTaggingJob] memory=#{memory_id} " \
      "emotions=#{emotions} flags=#{flags} arc=#{arc_subject.inspect} salience=#{salience}"
  rescue => e
    Rails.logger.warn "[MemoryTaggingJob] Failed for memory #{memory_id}: #{e.message}"
  end
end
