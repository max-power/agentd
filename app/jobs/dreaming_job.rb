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

    clusters    = cluster(memories)
    consolidated = 0
    deleted      = 0

    clusters.each do |cluster|
      next if cluster.size < MIN_CLUSTER_SIZE

      summary   = summarise(cluster)
      embedding = EmbeddingService.embed(summary)
      key       = cluster.map(&:key).compact.tally.max_by { |_, c| c }&.first

      agent.agent_memories.create!(
        content:   summary,
        key:       key,
        embedding: embedding,
        metadata:  {
          "consolidated"  => true,
          "source_count"  => cluster.size,
          "source_ids"    => cluster.map(&:id),
          "dream_at"      => Time.current.iso8601
        }
      )

      AgentMemory.where(id: cluster.map(&:id)).delete_all

      consolidated += 1
      deleted      += cluster.size
    end

    Rails.logger.info "[DreamingJob] #{agent.handle}: #{consolidated} cluster(s) consolidated, #{deleted} memories replaced"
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

  def dreamable_memories(agent)
    agent.agent_memories
      .where("created_at < ?", MIN_AGE_HOURS.hours.ago)
      .where("(metadata->>'consolidated')::boolean IS NOT TRUE")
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
