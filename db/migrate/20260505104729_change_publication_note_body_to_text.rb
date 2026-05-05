class ChangePublicationNoteBodyToText < ActiveRecord::Migration[8.1]
  def change
    change_column :publication_notes, :body, :text
  end
end
