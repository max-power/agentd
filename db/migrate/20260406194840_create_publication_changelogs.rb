class CreatePublicationChangelogs < ActiveRecord::Migration[8.1]
  def change
    create_table :publication_changelogs do |t|
      t.string :event_type
      t.jsonb :event_data
      t.string :previous_hash

      t.timestamps
    end
  end
end
