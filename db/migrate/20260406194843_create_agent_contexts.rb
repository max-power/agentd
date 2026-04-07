class CreateAgentContexts < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_contexts do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :key
      t.jsonb :value

      t.timestamps
    end
    add_index :agent_contexts, [ :agent_id, :key ], unique: true
  end
end
