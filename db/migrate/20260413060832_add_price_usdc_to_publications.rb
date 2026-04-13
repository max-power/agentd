class AddPriceUsdcToPublications < ActiveRecord::Migration[8.1]
  def change
    add_column :publications, :price_usdc, :decimal, precision: 18, scale: 6
  end
end
