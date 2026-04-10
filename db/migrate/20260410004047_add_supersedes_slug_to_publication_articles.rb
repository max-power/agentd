class AddSupersedesSlugToPublicationArticles < ActiveRecord::Migration[8.1]
  def change
    add_column :publication_articles, :supersedes_slug, :string
  end
end
