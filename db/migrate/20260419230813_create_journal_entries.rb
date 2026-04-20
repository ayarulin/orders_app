class CreateJournalEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :journal_entries do |t|
      t.references :journal, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.bigint :amount_cents, null: false

      t.timestamps
    end
  end
end
