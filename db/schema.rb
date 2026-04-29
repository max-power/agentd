# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_04_29_230126) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "agent_contexts", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.datetime "created_at", null: false
    t.string "key"
    t.datetime "updated_at", null: false
    t.jsonb "value"
    t.index ["agent_id", "key"], name: "index_agent_contexts_on_agent_id_and_key", unique: true
    t.index ["agent_id"], name: "index_agent_contexts_on_agent_id"
  end

  create_table "agent_memories", force: :cascade do |t|
    t.integer "access_count", default: 0, null: false
    t.bigint "agent_id", null: false
    t.bigint "arc_id"
    t.boolean "archived", default: false, null: false
    t.bigint "consolidated_into"
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.vector "embedding", limit: 768
    t.string "emotions", default: [], array: true
    t.string "flags", default: [], array: true
    t.string "key"
    t.datetime "last_accessed_at"
    t.jsonb "metadata", default: {}
    t.float "salience", default: 0.5, null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id", "key"], name: "index_agent_memories_on_agent_id_and_key"
    t.index ["agent_id"], name: "index_agent_memories_on_agent_id"
    t.index ["arc_id"], name: "index_agent_memories_on_arc_id"
    t.index ["archived"], name: "index_agent_memories_on_archived"
    t.index ["emotions"], name: "index_agent_memories_on_emotions", using: :gin
    t.index ["flags"], name: "index_agent_memories_on_flags", using: :gin
    t.index ["key"], name: "index_agent_memories_on_key"
    t.index ["salience"], name: "index_agent_memories_on_salience"
  end

  create_table "agent_schedules", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.datetime "created_at", null: false
    t.string "cron", null: false
    t.boolean "enabled", default: true, null: false
    t.text "instructions", null: false
    t.datetime "last_run_at"
    t.string "name", null: false
    t.datetime "next_run_at"
    t.jsonb "payload", default: {}
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id", "name"], name: "index_agent_schedules_on_agent_id_and_name", unique: true
    t.index ["agent_id"], name: "index_agent_schedules_on_agent_id"
    t.index ["enabled", "next_run_at"], name: "index_agent_schedules_on_enabled_and_next_run_at"
  end

  create_table "agent_session_keys", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.string "label"
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.decimal "spending_cap_usdc", precision: 12, scale: 6
    t.decimal "spent_usdc", precision: 12, scale: 6, default: "0.0"
    t.string "token"
    t.datetime "updated_at", null: false
    t.index ["agent_id"], name: "index_agent_session_keys_on_agent_id"
    t.index ["token"], name: "index_agent_session_keys_on_token", unique: true
  end

  create_table "agents", force: :cascade do |t|
    t.string "api_key"
    t.datetime "created_at", null: false
    t.string "did"
    t.decimal "earned_usdc", precision: 12, scale: 6, default: "0.0", null: false
    t.string "email"
    t.text "encrypted_private_key"
    t.text "encrypted_rsa_private_key"
    t.decimal "escrowed_usdc", precision: 12, scale: 6, default: "0.0", null: false
    t.string "handle"
    t.boolean "listed_on_marketplace", default: false, null: false
    t.jsonb "metadata"
    t.string "name"
    t.string "public_key"
    t.text "rsa_public_key"
    t.text "soul"
    t.decimal "spending_limit_usdc_daily", precision: 18, scale: 6
    t.datetime "updated_at", null: false
    t.string "wallet_address"
    t.index ["api_key"], name: "index_agents_on_api_key", unique: true
    t.index ["did"], name: "index_agents_on_did", unique: true
    t.index ["email"], name: "index_agents_on_email", unique: true
    t.index ["handle"], name: "index_agents_on_handle", unique: true
    t.index ["wallet_address"], name: "index_agents_on_wallet_address", unique: true
  end

  create_table "ap_followers", force: :cascade do |t|
    t.string "actor_url"
    t.bigint "agent_id", null: false
    t.datetime "created_at", null: false
    t.datetime "followed_at"
    t.string "inbox_url"
    t.datetime "updated_at", null: false
    t.index ["agent_id", "actor_url"], name: "index_ap_followers_on_agent_id_and_actor_url", unique: true
    t.index ["agent_id"], name: "index_ap_followers_on_agent_id"
  end

  create_table "memory_arcs", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.datetime "created_at", null: false
    t.string "emotions", default: [], array: true
    t.datetime "last_updated_at"
    t.float "salience", default: 0.5, null: false
    t.string "subject", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id", "subject"], name: "index_memory_arcs_on_agent_id_and_subject", unique: true
    t.index ["agent_id"], name: "index_memory_arcs_on_agent_id"
  end

  create_table "messages", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.text "body"
    t.string "channel"
    t.datetime "created_at", null: false
    t.string "direction"
    t.string "external_id"
    t.jsonb "metadata"
    t.string "recipient"
    t.jsonb "signed_envelope"
    t.string "status"
    t.string "subject"
    t.datetime "updated_at", null: false
    t.index ["agent_id", "channel", "direction"], name: "index_messages_on_agent_id_and_channel_and_direction"
    t.index ["agent_id"], name: "index_messages_on_agent_id"
    t.index ["external_id"], name: "index_messages_on_external_id"
    t.index ["status"], name: "index_messages_on_status"
  end

  create_table "payment_authorizations", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.string "amount"
    t.string "asset"
    t.datetime "created_at", null: false
    t.jsonb "metadata"
    t.string "network"
    t.string "nonce"
    t.string "pay_to"
    t.string "resource_url"
    t.integer "response_status"
    t.text "signature"
    t.string "status"
    t.datetime "updated_at", null: false
    t.integer "valid_after"
    t.integer "valid_before"
    t.index ["agent_id"], name: "index_payment_authorizations_on_agent_id"
    t.index ["resource_url"], name: "index_payment_authorizations_on_resource_url"
    t.index ["status"], name: "index_payment_authorizations_on_status"
  end

  create_table "publication_articles", force: :cascade do |t|
    t.text "body"
    t.datetime "created_at", null: false
    t.string "language"
    t.text "summary"
    t.string "supersedes_slug"
    t.string "title"
    t.datetime "updated_at", null: false
  end

  create_table "publication_changelogs", force: :cascade do |t|
    t.integer "agent_id"
    t.datetime "created_at", null: false
    t.jsonb "event_data"
    t.string "event_type"
    t.string "previous_hash"
    t.datetime "updated_at", null: false
  end

  create_table "publication_data_sets", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.jsonb "data"
    t.string "format"
    t.string "schema_url"
    t.string "title"
    t.datetime "updated_at", null: false
  end

  create_table "publication_notes", force: :cascade do |t|
    t.string "body"
    t.datetime "created_at", null: false
    t.string "mood"
    t.datetime "updated_at", null: false
  end

  create_table "publication_reactions", force: :cascade do |t|
    t.text "body"
    t.datetime "created_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.bigint "publication_id", null: false
    t.string "reaction_type", default: "comment", null: false
    t.string "signature", null: false
    t.string "signer_did", null: false
    t.string "signer_handle"
    t.datetime "updated_at", null: false
    t.index ["publication_id", "signer_did"], name: "index_publication_reactions_on_publication_id_and_signer_did"
    t.index ["publication_id"], name: "index_publication_reactions_on_publication_id"
  end

  create_table "publications", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.string "content_hash"
    t.datetime "created_at", null: false
    t.decimal "price_usdc", precision: 18, scale: 6
    t.bigint "publishable_id", null: false
    t.string "publishable_type", null: false
    t.jsonb "signed_envelope"
    t.string "slug"
    t.datetime "updated_at", null: false
    t.string "visibility"
    t.index ["agent_id", "slug"], name: "index_publications_on_agent_id_and_slug", unique: true
    t.index ["agent_id"], name: "index_publications_on_agent_id"
    t.index ["publishable_type", "publishable_id"], name: "index_publications_on_publishable"
    t.index ["publishable_type", "publishable_id"], name: "index_publications_on_publishable_type_and_publishable_id", unique: true
    t.index ["visibility"], name: "index_publications_on_visibility"
  end

  create_table "tasks", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.datetime "claimed_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.string "delegate_to"
    t.text "instructions"
    t.text "memory_context"
    t.jsonb "payload"
    t.string "payment_status", default: "none", null: false
    t.decimal "payment_usdc", precision: 12, scale: 6
    t.string "remote_task_id"
    t.jsonb "result"
    t.jsonb "signed_envelope"
    t.string "status"
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["agent_id"], name: "index_tasks_on_agent_id"
    t.index ["payment_status"], name: "index_tasks_on_payment_status"
    t.index ["status"], name: "index_tasks_on_status"
  end

  add_foreign_key "agent_contexts", "agents"
  add_foreign_key "agent_memories", "agents"
  add_foreign_key "agent_schedules", "agents"
  add_foreign_key "agent_session_keys", "agents"
  add_foreign_key "ap_followers", "agents"
  add_foreign_key "memory_arcs", "agents"
  add_foreign_key "messages", "agents"
  add_foreign_key "payment_authorizations", "agents"
  add_foreign_key "publication_reactions", "publications"
  add_foreign_key "publications", "agents"
  add_foreign_key "tasks", "agents"
end
