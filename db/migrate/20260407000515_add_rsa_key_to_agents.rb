class AddRsaKeyToAgents < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :rsa_public_key, :text
    add_column :agents, :encrypted_rsa_private_key, :text
  end
end
