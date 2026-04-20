class CreateAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.references :user, null: true, foreign_key: { on_delete: :restrict }
      t.string :kind, null: false
      t.bigint :balance_cents, null: false, default: 0

      t.timestamps
    end

    add_check_constraint :accounts, "kind IN ('external', 'user', 'platform')", name: :accounts_kind_check
    add_check_constraint :accounts, "(kind = 'user' AND user_id IS NOT NULL) OR (kind != 'user' AND user_id IS NULL)", name: :accounts_user_id_consistency_check
    add_check_constraint :accounts, "kind != 'user' OR balance_cents >= 0", name: :accounts_user_non_negative_check
    add_check_constraint :accounts, "kind != 'external' OR balance_cents <= 0", name: :accounts_external_funding_non_positive_check

    add_index :accounts, :kind
    add_index :accounts, :user_id, unique: true, where: "kind = 'user'", name: :index_accounts_on_user_id_where_kind_user
    add_index :accounts, :kind, unique: true, where: "kind IN ('platform', 'external')", name: :index_accounts_on_kind_where_platform_or_external
  end
end
