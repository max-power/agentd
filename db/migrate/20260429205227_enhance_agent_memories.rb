class EnhanceAgentMemories < ActiveRecord::Migration[8.1]
  def change
    # Salience score (0.0 - 1.0) — determines importance and fading behaviour
    add_column :agent_memories, :salience,         :float,    default: 0.5, null: false

    # Emotional tone extracted by LLM at storage time
    add_column :agent_memories, :emotions,         :string,   array: true, default: []

    # Semantic flags: CORE, SENSITIVE, PIVOT, DECISION, TECHNICAL, GENESIS, ORIGIN
    add_column :agent_memories, :flags,            :string,   array: true, default: []

    # Retrieval tracking — accessed memories gain salience
    add_column :agent_memories, :access_count,     :integer,  default: 0, null: false
    add_column :agent_memories, :last_accessed_at, :datetime

    # Consolidation tracking
    add_column :agent_memories, :consolidated_into, :bigint   # FK → agent_memories.id
    add_column :agent_memories, :archived,          :boolean, default: false, null: false

    # Arc association
    add_column :agent_memories, :arc_id,           :bigint    # FK → memory_arcs.id

    add_index :agent_memories, :salience
    add_index :agent_memories, :emotions, using: :gin
    add_index :agent_memories, :flags,    using: :gin
    add_index :agent_memories, :archived
    add_index :agent_memories, :arc_id
  end
end
