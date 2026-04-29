# Nightly job that decays salience for old, unprotected memories.
# Memories that haven't been accessed in MIN_AGE_DAYS are faded by FADE_FACTOR.
# Once salience drops below FADE_THRESHOLD, the memory is archived (soft-deleted).
# Arc saliences are also gently faded when they haven't been updated recently.
class MemoryFadeJob < ApplicationJob
  queue_as :default

  FADE_FACTOR    = 0.9   # multiply salience by this each run
  FADE_THRESHOLD = 0.1   # archive when salience falls below this
  MIN_AGE_DAYS   = 30    # don't touch memories younger than this

  def perform(agent_id = nil)
    agents = agent_id ? Agent.where(id: agent_id) : Agent.all
    agents.find_each do |agent|
      fade_for(agent)
    rescue => e
      Rails.logger.error "[MemoryFadeJob] Failed for agent #{agent.handle}: #{e.message}"
    end
  end

  private

  def fade_for(agent)
    cutoff = MIN_AGE_DAYS.days.ago
    faded  = 0
    pruned = 0

    # Only fade active, unprotected memories that haven't been accessed recently
    agent.agent_memories
      .active
      .unprotected
      .where("created_at < ?", cutoff)
      .where("last_accessed_at IS NULL OR last_accessed_at < ?", cutoff)
      .find_each do |memory|
        new_salience = (memory.salience * FADE_FACTOR).round(4)

        if new_salience < FADE_THRESHOLD
          memory.update_columns(archived: true, salience: new_salience)
          pruned += 1
        else
          memory.update_columns(salience: new_salience)
          faded += 1
        end
      end

    # Gently fade arcs that haven't been updated recently (floor at 0.1 — arcs don't vanish)
    agent.memory_arcs
      .where("last_updated_at < ? OR last_updated_at IS NULL", cutoff)
      .find_each do |arc|
        new_salience = [ (arc.salience * FADE_FACTOR).round(4), 0.1 ].max
        arc.update_columns(salience: new_salience)
      end

    Rails.logger.info "[MemoryFadeJob] #{agent.handle}: #{faded} faded, #{pruned} archived"
  end
end
