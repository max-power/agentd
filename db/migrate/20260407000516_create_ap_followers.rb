class CreateApFollowers < ActiveRecord::Migration[8.1]
  def change
    create_table :ap_followers do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :actor_url
      t.string :inbox_url
      t.datetime :followed_at

      t.timestamps
    end
    add_index :ap_followers, [:agent_id, :actor_url], unique: true
  end
end
