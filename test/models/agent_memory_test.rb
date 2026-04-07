require "test_helper"

class AgentMemoryTest < ActiveSupport::TestCase
  setup do
    @agent = build_agent(handle: "mem-test-#{SecureRandom.hex(3)}")
  end

  test "stores content and embedding" do
    with_fake_embeddings do
      mem = @agent.agent_memories.create!(
        content:   "Rails 8 is great for agents",
        key:       "project",
        embedding: EmbeddingService.embed("Rails 8 is great for agents")
      )
      assert mem.persisted?
      assert_equal "project", mem.key
    end
  end

  test "semantic search returns nearest neighbors" do
    with_fake_embeddings do
      e1 = Array.new(768, 0.1)
      e2 = Array.new(768, 0.9)

      m1 = @agent.agent_memories.create!(content: "close match", embedding: e1)
      m2 = @agent.agent_memories.create!(content: "far away",    embedding: e2)

      results = @agent.agent_memories
        .nearest_neighbors(:embedding, e1, distance: "cosine")
        .limit(2)

      assert_equal m1.id, results.first.id
    end
  end

  test "with_key scope filters correctly" do
    with_fake_embeddings do
      emb = EmbeddingService.embed("test")
      @agent.agent_memories.create!(content: "tagged",   key: "research", embedding: emb)
      @agent.agent_memories.create!(content: "untagged", key: nil,        embedding: emb)

      assert_equal 1, @agent.agent_memories.with_key("research").count
    end
  end
end
