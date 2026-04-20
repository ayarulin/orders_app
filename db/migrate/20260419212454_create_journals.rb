class CreateJournals < ActiveRecord::Migration[8.1]
  def change
    create_table :journals do |t|
      t.references :order, null: true, foreign_key: { on_delete: :restrict }
      t.references :original_journal, null: true, foreign_key: { to_table: :journals, on_delete: :restrict }
      t.string :kind, null: false

      t.timestamps
    end

    add_check_constraint :journals, "kind IN ('top_up', 'charge', 'reversal')", name: :journals_kind_check
    add_check_constraint :journals, "kind != 'top_up' OR (order_id IS NULL AND original_journal_id IS NULL)", name: :journals_top_up_references_check
    add_check_constraint :journals, "kind != 'charge' OR (order_id IS NOT NULL AND original_journal_id IS NULL)", name: :journals_charge_references_check
    add_check_constraint :journals, "kind != 'reversal' OR (order_id IS NOT NULL AND original_journal_id IS NOT NULL)", name: :journals_reversal_references_check

    add_index :journals, [:order_id, :kind], where: "order_id IS NOT NULL", name: :index_journals_on_order_id_and_kind
    add_index :journals, :original_journal_id, unique: true, where: "kind = 'reversal'", name: :index_journals_on_original_journal_id_where_reversal
    add_index :journals, :order_id, unique: true, where: "kind = 'charge'", name: :index_journals_on_order_id_where_charge
  end
end
