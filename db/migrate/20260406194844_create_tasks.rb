class CreateTasks < ActiveRecord::Migration[8.1]
  def change
    create_table :tasks do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :title
      t.text :instructions
      t.jsonb :payload
      t.string :status
      t.jsonb :result
      t.datetime :claimed_at
      t.datetime :completed_at
      t.jsonb :signed_envelope

      t.timestamps
    end
    add_index :tasks, :status
  end
end
