class CreateAgentSessionKeys < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_session_keys do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :token
      t.string :label
      t.datetime :expires_at
      t.decimal :spending_cap_usdc, precision: 12, scale: 6
      t.decimal :spent_usdc,        precision: 12, scale: 6, default: "0"
      t.datetime :revoked_at
      t.datetime :last_used_at

      t.timestamps
    end
    add_index :agent_session_keys, :token, unique: true
  end
end
