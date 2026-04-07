class AddEncryptedPrivateKeyToAgents < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :encrypted_private_key, :text
  end
end
