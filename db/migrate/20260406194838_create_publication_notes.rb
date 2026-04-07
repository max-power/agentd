class CreatePublicationNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :publication_notes do |t|
      t.string :body
      t.string :mood

      t.timestamps
    end
  end
end
