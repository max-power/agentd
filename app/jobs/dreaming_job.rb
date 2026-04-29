class DreamingJob < ApplicationJob
  queue_as :default

  SIMILARITY_THRESHOLD = 0.15  # cosine distance — lower = more similar
  MIN_CLUSTER_SIZE     = 2     # minimum memories to consolidate
  MIN_AGE_HOURS        = 1     # only touch memories older than this

  SYSTEM_PROMPT = <<~PROMPT.strip
    You are a memory consolidation assistant. Your job is to merge several related memories
    into a single, concise, accurate summary that preserves all important facts.
    Write only the consolidated memory text — no preamble, no meta-commentary.
  PROMPT

  def perform(agent_id = nil)
    agents = agent_id ? Agent.where(id: agent_id) : Agent.all
    agents.find_each do |agent|
      dream_for(agent)
    rescue => e
      Rails.logger.error "[DreamingJob] Failed for agent #{agent.handle}: #{e.message}"
    end
  end

  private

  def dream_for(agent)
    memories = dreamable_memories(agent)
    return if memories.empty?

    Rails.logger.info "[DreamingJob] #{agent.handle}: #{memories.size} dreamable memories"

    clusters     = cluster(memories)
    consolidated = 0
    archived     = 0

    clusters.each do |cluster|
      next if cluster.size < MIN_CLUSTER_SIZE

      summary   = summarise(cluster)
      embedding = EmbeddingService.embed(summary)

      # Inherit the dominant key from the cluster
      key = cluster.map(&:key).compact.tally.max_by { |_, c| c }&.first

      # Pool flags and emotions from all cluster members for initial salience
      pooled_flags    = cluster.flat_map(&:flags).uniq
      pooled_emotions = cluster.flat_map(&:emotions).uniq

      # Inherit the highest-salience arc from the cluster, if any
      arc_id = cluster.map(&:arc_id).compact.tally.max_by { |_, c| c }&.first

      new_memory = agent.agent_memories.create!(
        content:   summary,
        key:       key,
        embedding: embedding,
        arc_id:    arc_id,
        salience:  AgentMemory.initial_salience(flags: pooled_flags, emotions: pooled_emotions),
        flags:     pooled_flags,
        emotions:  pooled_emotions,
        metadata:  {
          "consolidated"  => true,
          "source_count"  => cluster.size,
          "source_ids"    => cluster.map(&:id),
          "dream_at"      => Time.current.iso8601
        }
      )

      # Archive source memories instead of deleting — preserves history
      AgentMemory
        .where(id: cluster.map(&:id))
        .update_all(archived: true, consolidated_into: new_memory.id)

      # Re-tag the consolidated memory async so arc emotion sequences stay current
      MemoryTaggingJob.perform_later(new_memory.id)

      consolidated += 1
      archived     += cluster.size
    end

    Rails.logger.info "[DreamingJob] #{agent.handle}: #{consolidated} cluster(s) consolidated, #{archived} memories archived"
  end

  # Greedy clustering by cosine similarity using the neighbor gem
  def cluster(memories)
    processed = Set.new
    clusters  = []

    memories.each do |memory|
      next if processed.include?(memory.id)

      neighbors = memory
        .nearest_neighbors(:embedding, distance: "cosine")
        .where(id: memories.map(&:id))
        .where("neighbor_distance < ?", SIMILARITY_THRESHOLD)
        .where.not(id: memory.id)
        .to_a

      cluster_members = [ memory ] + neighbors.reject { |n| processed.include?(n.id) }

      cluster_members.each { |m| processed.add(m.id) }
      clusters << cluster_members
    end

    clusters
  end

  # Use dreamable scope: active, unprotected, not consolidated, older than MIN_AGE_HOURS
  def dreamable_memories(agent)
    agent.agent_memories
      .dreamable
      .where("created_at < ?", MIN_AGE_HOURS.hours.ago)
      .order(created_at: :asc)
      .to_a
  end

  def summarise(cluster)
    texts = cluster.each_with_index.map { |m, i| "#{i + 1}. #{m.content}" }.join("\n\n")

    LlmService.complete(
      "Consolidate these related memories into one concise summary:\n\n#{texts}",
      system: SYSTEM_PROMPT
    )
  rescue => e
    Rails.logger.warn "[DreamingJob] LLM summarisation failed, falling back to merge: #{e.message}"
    cluster.map(&:content).join(" | ")
  end
end
