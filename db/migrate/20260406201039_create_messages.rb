class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :channel
      t.string :direction
      t.string :recipient
      t.string :subject
      t.text :body
      t.jsonb :metadata
      t.string :external_id
      t.string :status
      t.jsonb :signed_envelope

      t.timestamps
    end
    add_index :messages, [ :agent_id, :channel, :direction ]
    add_index :messages, :status
    add_index :messages, :external_id
  end
end
