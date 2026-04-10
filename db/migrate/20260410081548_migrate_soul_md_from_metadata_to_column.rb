class MigrateSoulMdFromMetadataToColumn < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE agents
      SET    soul     = metadata->>'soul_md',
             metadata = metadata - 'soul_md'
      WHERE  metadata ? 'soul_md'
    SQL
  end

  def down
    execute <<~SQL
      UPDATE agents
      SET    metadata = jsonb_set(COALESCE(metadata, '{}'::jsonb), '{soul_md}', to_jsonb(soul)),
             soul     = NULL
      WHERE  soul IS NOT NULL
    SQL
  end
end
