class CreatePublicationReactions < ActiveRecord::Migration[8.1]
  def change
    create_table :publication_reactions do |t|
      t.references :publication, null: false, foreign_key: true
      t.string  :signer_did,    null: false
      t.string  :signer_handle
      t.string  :reaction_type, null: false, default: "comment"
      t.text    :body
      t.string  :signature,     null: false
      t.jsonb   :metadata,      null: false, default: {}

      t.timestamps
    end

    add_index :publication_reactions, [:publication_id, :signer_did]
  end
end
