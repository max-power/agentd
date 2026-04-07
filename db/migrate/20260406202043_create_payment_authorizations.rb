class CreatePaymentAuthorizations < ActiveRecord::Migration[8.1]
  def change
    create_table :payment_authorizations do |t|
      t.references :agent, null: false, foreign_key: true
      t.string :resource_url
      t.string :pay_to
      t.string :amount
      t.string :asset
      t.string :network
      t.string :nonce
      t.integer :valid_after
      t.integer :valid_before
      t.text :signature
      t.string :status
      t.integer :response_status
      t.jsonb :metadata

      t.timestamps
    end
    add_index :payment_authorizations, :status
    add_index :payment_authorizations, :resource_url
  end
end
