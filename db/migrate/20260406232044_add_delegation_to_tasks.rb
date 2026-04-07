class AddDelegationToTasks < ActiveRecord::Migration[8.1]
  def change
    add_column :tasks, :delegate_to, :string
    add_column :tasks, :remote_task_id, :string
  end
end
