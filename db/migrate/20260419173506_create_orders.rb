class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :orders do |t|
      t.references :user, null: false, foreign_key: { on_delete: :restrict }
      t.string :state, null: false
      t.bigint :total_amount_cents, null: false, default: 0

      t.timestamps
    end

    add_check_constraint :orders, "state IN ('pending', 'completed', 'cancelled')", name: :orders_state_check
    add_check_constraint :orders, "total_amount_cents > 0", name: :orders_amount_positive

    add_index :orders, :state
  end
end
