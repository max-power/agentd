class CreateMemoryArcs < ActiveRecord::Migration[8.1]
  def change
    create_table :memory_arcs do |t|
      t.bigint   :agent_id,        null: false
      t.string   :subject,         null: false   # "Kevin's knee", "the garden project"
      t.string   :emotions,        array: true, default: []  # emotion sequence over time
      t.float    :salience,        default: 0.5, null: false
      t.datetime :last_updated_at
      t.timestamps
    end

    add_index :memory_arcs, :agent_id
    add_index :memory_arcs, [ :agent_id, :subject ], unique: true
    add_foreign_key :memory_arcs, :agents
  end
end
