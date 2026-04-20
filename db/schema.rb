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

ActiveRecord::Schema[8.1].define(version: 2026_04_20_140746) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "accounts", force: :cascade do |t|
    t.bigint "balance_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.string "kind", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["kind"], name: "index_accounts_on_kind"
    t.index ["kind"], name: "index_accounts_on_kind_where_platform_or_external", unique: true, where: "((kind)::text = ANY ((ARRAY['platform'::character varying, 'external'::character varying])::text[]))"
    t.index ["user_id"], name: "index_accounts_on_user_id"
    t.index ["user_id"], name: "index_accounts_on_user_id_where_kind_user", unique: true, where: "((kind)::text = 'user'::text)"
    t.check_constraint "kind::text <> 'external'::text OR balance_cents <= 0", name: "accounts_external_funding_non_positive_check"
    t.check_constraint "kind::text <> 'user'::text OR balance_cents >= 0", name: "accounts_user_non_negative_check"
    t.check_constraint "kind::text = 'user'::text AND user_id IS NOT NULL OR kind::text <> 'user'::text AND user_id IS NULL", name: "accounts_user_id_consistency_check"
    t.check_constraint "kind::text = ANY (ARRAY['external'::character varying, 'user'::character varying, 'platform'::character varying]::text[])", name: "accounts_kind_check"
  end

  create_table "journal_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "amount_cents", null: false
    t.datetime "created_at", null: false
    t.bigint "journal_id", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_journal_entries_on_account_id"
    t.index ["journal_id"], name: "index_journal_entries_on_journal_id"
  end

  create_table "journals", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "kind", null: false
    t.bigint "order_id"
    t.bigint "original_journal_id"
    t.datetime "updated_at", null: false
    t.index ["order_id", "kind"], name: "index_journals_on_order_id_and_kind", where: "(order_id IS NOT NULL)"
    t.index ["order_id"], name: "index_journals_on_order_id"
    t.index ["order_id"], name: "index_journals_on_order_id_where_charge", unique: true, where: "((kind)::text = 'charge'::text)"
    t.index ["original_journal_id"], name: "index_journals_on_original_journal_id"
    t.index ["original_journal_id"], name: "index_journals_on_original_journal_id_where_reversal", unique: true, where: "((kind)::text = 'reversal'::text)"
    t.check_constraint "kind::text <> 'charge'::text OR order_id IS NOT NULL AND original_journal_id IS NULL", name: "journals_charge_references_check"
    t.check_constraint "kind::text <> 'reversal'::text OR order_id IS NOT NULL AND original_journal_id IS NOT NULL", name: "journals_reversal_references_check"
    t.check_constraint "kind::text <> 'top_up'::text OR order_id IS NULL AND original_journal_id IS NULL", name: "journals_top_up_references_check"
    t.check_constraint "kind::text = ANY (ARRAY['top_up'::character varying, 'charge'::character varying, 'reversal'::character varying]::text[])", name: "journals_kind_check"
  end

  create_table "orders", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "state", null: false
    t.bigint "total_amount_cents", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["state"], name: "index_orders_on_state"
    t.index ["user_id"], name: "index_orders_on_user_id"
    t.check_constraint "state::text = ANY (ARRAY['pending'::character varying, 'completed'::character varying, 'cancelled'::character varying]::text[])", name: "orders_state_check"
    t.check_constraint "total_amount_cents > 0", name: "orders_amount_positive"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "index_users_on_deleted_at", where: "(deleted_at IS NULL)"
  end

  add_foreign_key "accounts", "users", on_delete: :restrict
  add_foreign_key "journal_entries", "accounts", on_delete: :restrict
  add_foreign_key "journal_entries", "journals", on_delete: :restrict
  add_foreign_key "journals", "journals", column: "original_journal_id", on_delete: :restrict
  add_foreign_key "journals", "orders", on_delete: :restrict
  add_foreign_key "orders", "users", on_delete: :restrict
end
