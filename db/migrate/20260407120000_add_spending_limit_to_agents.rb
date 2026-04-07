class AddSpendingLimitToAgents < ActiveRecord::Migration[8.0]
  def change
    add_column :agents, :spending_limit_usdc_daily, :decimal, precision: 18, scale: 6
  end
end
