class CreateJournalEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :journal_entries do |t|
      t.references :journal, null: false, foreign_key: { on_delete: :restrict }
      t.references :account, null: false, foreign_key: { on_delete: :restrict }
      t.bigint :amount_cents, null: false

      t.timestamps
    end
  end
end
