class CreateAgentSchedules < ActiveRecord::Migration[8.0]
  def change
    create_table :agent_schedules do |t|
      t.references :agent, null: false, foreign_key: true
      t.string   :name,          null: false
      t.string   :cron,          null: false   # e.g. "0 8 * * *"
      t.string   :title,         null: false   # task title to create
      t.text     :instructions,  null: false   # task instructions
      t.jsonb    :payload,       default: {}
      t.boolean  :enabled,       default: true, null: false
      t.datetime :last_run_at
      t.datetime :next_run_at

      t.timestamps
    end

    add_index :agent_schedules, [ :agent_id, :name ], unique: true
    add_index :agent_schedules, [ :enabled, :next_run_at ]
  end
end
