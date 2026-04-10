class AddSoulToAgents < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :soul, :text
  end
end
