class CreatePublicationDataSets < ActiveRecord::Migration[8.1]
  def change
    create_table :publication_data_sets do |t|
      t.string :title
      t.jsonb :data
      t.string :schema_url
      t.string :format

      t.timestamps
    end
  end
end
