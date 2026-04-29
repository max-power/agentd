class MemoryInjectJob < ApplicationJob
  queue_as :default

  MAX_MEMORIES   = 5
  MAX_ARCS       = 3
  MIN_DISTANCE   = 0.65  # cosine distance threshold — ignore distant matches
  FALLBACK_COUNT = 3     # top-salience memories used when nothing is semantically close

  def perform(task_id)
    task  = Task.find_by(id: task_id)
    return unless task
    return if task.memory_context.present?          # already injected
    return if task.status != "pending"              # too late

    agent = task.agent
    return unless agent.agent_memories.active.exists?

    # -- Semantic search against title + instructions -----------------------
    query     = [task.title, task.instructions&.first(400)].compact.join(" ")
    embedding = EmbeddingService.embed(query)

    semantic_memories = agent.agent_memories.active
      .nearest_neighbors(:embedding, embedding, distance: "cosine")
      .limit(MAX_MEMORIES)
      .to_a
      .select { |m| m.neighbor_distance <= MIN_DISTANCE }

    # -- Top CORE memories not already in the semantic set ------------------
    semantic_ids = semantic_memories.map(&:id)
    core_memories = agent.agent_memories.active
      .where("flags && ARRAY['CORE']::varchar[]")
      .where.not(id: semantic_ids)
      .order(salience: :desc)
      .limit(2)
      .to_a

    all_memories = (semantic_memories + core_memories).uniq(&:id)

    # -- Fallback: nothing passed the distance filter → use top-salience ----
    if all_memories.empty?
      all_memories = agent.agent_memories.active
        .order(salience: :desc)
        .limit(FALLBACK_COUNT)
        .to_a
    end

    return if all_memories.empty?

    # -- Active arcs ---------------------------------------------------------
    arcs = agent.memory_arcs.order(salience: :desc).limit(MAX_ARCS)

    # -- Build Markdown block ------------------------------------------------
    lines  = ["<!-- memory_context:auto-injected -->"]
    lines << "## Memory Context"
    lines << "*Relevant memories surfaced automatically — use as background knowledge.*"
    lines << ""

    if arcs.any?
      arc_labels = arcs.map { |a| "#{a.subject} (#{a.salience.round(2)})" }.join(" · ")
      lines << "**Active themes:** #{arc_labels}"
      lines << ""
    end

    all_memories.each do |m|
      flags_str    = m.flags.join(", ")
      flags_part   = flags_str.present? ? " [#{flags_str}]" : ""
      salience_str = "(#{m.salience.round(2)})"
      key_part     = m.key ? " · #{m.key}" : ""
      excerpt      = m.content.truncate(280)
      lines << "- #{salience_str}#{flags_part}#{key_part} #{excerpt}"
    end

    task.update_columns(memory_context: lines.join("\n"))

    Rails.logger.info "[MemoryInjectJob] task=#{task.id} agent=#{agent.handle} " \
                      "memories=#{all_memories.size} arcs=#{arcs.size}"
  rescue => e
    Rails.logger.error "[MemoryInjectJob] task=#{task_id}: #{e.message}"
  end
end
