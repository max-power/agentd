class AddListedOnMarketplaceToAgents < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :listed_on_marketplace, :boolean, default: false, null: false
  end
end
