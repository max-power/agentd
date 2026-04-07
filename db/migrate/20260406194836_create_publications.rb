class CreatePublications < ActiveRecord::Migration[8.1]
  def change
    create_table :publications do |t|
      t.references :agent, null: false, foreign_key: true
      t.references :publishable, polymorphic: true, null: false
      t.string :slug
      t.string :visibility
      t.string :content_hash
      t.jsonb :signed_envelope

      t.timestamps
    end
    add_index :publications, [ :agent_id, :slug ], unique: true
    add_index :publications, [ :publishable_type, :publishable_id ], unique: true
    add_index :publications, :visibility
  end
end
