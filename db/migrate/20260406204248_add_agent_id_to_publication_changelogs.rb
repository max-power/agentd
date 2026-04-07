class AddAgentIdToPublicationChangelogs < ActiveRecord::Migration[8.1]
  def change
    add_column :publication_changelogs, :agent_id, :integer
  end
end
