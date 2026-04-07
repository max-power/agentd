class CreatePublicationArticles < ActiveRecord::Migration[8.1]
  def change
    create_table :publication_articles do |t|
      t.string :title
      t.text :body
      t.text :summary
      t.string :language

      t.timestamps
    end
  end
end
