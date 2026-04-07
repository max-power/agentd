class CreateAgentMemories < ActiveRecord::Migration[8.0]
  def change
    create_table :agent_memories do |t|
      t.references :agent, null: false, foreign_key: true
      t.text     :content,    null: false
      t.string   :key                           # optional namespacing key
      t.jsonb    :metadata,   default: {}
      t.vector   :embedding,  limit: 768        # nomic-embed-text dimensions

      t.timestamps
    end

    add_index :agent_memories, :key
    add_index :agent_memories, [ :agent_id, :key ]
  end
end
