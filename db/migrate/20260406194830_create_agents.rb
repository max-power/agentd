class CreateAgents < ActiveRecord::Migration[8.1]
  def change
    create_table :agents do |t|
      t.string :handle
      t.string :name
      t.string :email
      t.string :public_key
      t.string :wallet_address
      t.string :did
      t.string :api_key
      t.jsonb :metadata

      t.timestamps
    end
    add_index :agents, :handle, unique: true
    add_index :agents, :email, unique: true
    add_index :agents, :api_key, unique: true
    add_index :agents, :wallet_address, unique: true
    add_index :agents, :did, unique: true
  end
end
