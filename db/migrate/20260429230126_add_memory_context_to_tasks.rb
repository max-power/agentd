class AddMemoryContextToTasks < ActiveRecord::Migration[8.1]
  def change
    add_column :tasks, :memory_context, :text
  end
end
