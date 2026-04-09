class AddEscrowToAgentsAndTasks < ActiveRecord::Migration[8.1]
  def change
    add_column :agents, :escrowed_usdc, :decimal, precision: 12, scale: 6, default: "0", null: false
    add_column :agents, :earned_usdc,   :decimal, precision: 12, scale: 6, default: "0", null: false

    add_column :tasks, :payment_usdc,   :decimal, precision: 12, scale: 6
    add_column :tasks, :payment_status, :string,  default: "none", null: false

    add_index :tasks, :payment_status
  end
end
