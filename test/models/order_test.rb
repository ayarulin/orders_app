require "test_helper"

class OrderTest < ActiveSupport::TestCase
  setup do
    @platform_account = Account.platform
    @external_account = Account.external

    @platform_account.update!(balance_cents: 0)
    @external_account.update!(balance_cents: 0)

    @user = User.create!(name: "Order User")
    @user_account = @user.account
    @user_account.update!(balance_cents: 2000)

    @order = Order.create!(user: @user, state: :pending, total_amount_cents: 1000)
  end

  test "complete posts charge and moves state to completed" do
    assert_equal "pending", @order.state

    assert_difference "Journal.where(kind: 'charge').count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        @order.complete
      end
    end

    assert_equal "completed", @order.reload.state
    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents

    charge = Journal.find_by!(order_id: @order.id, kind: :charge)
    assert_equal 2, charge.entries.count
  end

  test "cancel after completion posts reversal and moves state to cancelled" do
    @order.complete
    assert_equal "completed", @order.reload.state

    assert_difference "Journal.where(kind: 'reversal').count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        @order.cancel
      end
    end

    assert_equal "cancelled", @order.reload.state
    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "complete fails with insufficient funds and does not post" do
    @user_account.update!(balance_cents: 500)

    assert_no_difference "Journal.where(kind: 'charge').count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Order::InsufficientFunds) do
          @order.complete
        end
      end
    end

    assert_equal "pending", @order.reload.state
    assert_equal 500, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "complete rejects invalid transitions" do
    @order.update!(state: :cancelled)

    assert_no_difference "Journal.count" do
      assert_raises(Order::InvalidTransition) do
        @order.complete
      end
    end

    assert_equal "cancelled", @order.reload.state
  end

  test "complete reconciles pending order when a charge already exists" do
    Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -@order.total_amount_cents },
        { account_id: @platform_account.id, amount_cents: @order.total_amount_cents }
      ]
    )

    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents

    result = nil

    assert_no_difference "Journal.where(kind: 'charge').count" do
      assert_no_difference "Journal::Entry.count" do
        result = @order.complete
      end
    end

    assert_equal :reconciled, result
    assert_equal "completed", @order.reload.state
    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents
  end

  test "complete raises reconciliation required when pending order charge was already reversed" do
    charge = Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -@order.total_amount_cents },
        { account_id: @platform_account.id, amount_cents: @order.total_amount_cents }
      ]
    )
    Journal.post(
      kind: :reversal,
      order: @order,
      original_journal: charge,
      lines: charge.entries.map { |e| { account_id: e.account_id, amount_cents: -e.amount_cents } }
    )

    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents

    assert_no_difference "Journal.count" do
      assert_raises(Order::ReconciliationRequired) do
        @order.complete
      end
    end

    assert_equal "pending", @order.reload.state
    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "complete raises reconciliation required when pending order has existing charge with wrong amount" do
    Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -900 },
        { account_id: @platform_account.id, amount_cents: 900 }
      ]
    )

    assert_equal 1100, @user_account.reload.balance_cents
    assert_equal 900, @platform_account.reload.balance_cents

    assert_no_difference "Journal.where(kind: 'charge').count" do
      assert_raises(Order::ReconciliationRequired) do
        @order.complete
      end
    end

    assert_equal "pending", @order.reload.state
  end

  test "complete raises reconciliation required when pending order has existing charge with unexpected accounts" do
    other_user = User.create!(name: "Other User")
    other_account = other_user.account
    other_account.update!(balance_cents: 0)

    Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -@order.total_amount_cents },
        { account_id: other_account.id, amount_cents: @order.total_amount_cents }
      ]
    )

    assert_no_difference "Journal.where(kind: 'charge').count" do
      assert_raises(Order::ReconciliationRequired) do
        @order.complete
      end
    end

    assert_equal "pending", @order.reload.state
  end

  test "cancel from pending moves state to cancelled without posting" do
    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        @order.cancel
      end
    end

    assert_equal "cancelled", @order.reload.state
    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "cancel from cancelled is idempotent" do
    @order.update!(state: :cancelled)

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_equal :already_cancelled, @order.cancel
      end
    end

    assert_equal "cancelled", @order.reload.state
  end

  test "cancel on completed order without a charge raises ChargeNotFound" do
    completed_order = Order.create!(user: @user, state: :completed, total_amount_cents: 1000)

    assert_no_difference "Journal.count" do
      assert_raises(Order::ChargeNotFound) do
        completed_order.cancel
      end
    end

    assert_equal "completed", completed_order.reload.state
  end

  test "cancel on completed order is idempotent when reversal already exists" do
    @order.complete
    assert_equal "completed", @order.reload.state

    charge = Journal.find_by!(order_id: @order.id, kind: :charge)
    Journal.post(
      kind: :reversal,
      order: @order,
      original_journal: charge,
      lines: charge.entries.map { |e| { account_id: e.account_id, amount_cents: -e.amount_cents } }
    )

    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents

    assert_no_difference "Journal.where(kind: 'reversal').count" do
      assert_equal :cancelled, @order.cancel
    end

    assert_equal "cancelled", @order.reload.state
    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "cancel on completed order raises reconciliation required when existing reversal is invalid" do
    @order.complete
    charge = Journal.find_by!(order_id: @order.id, kind: :charge)

    invalid_reversal = Journal.create!(
      kind: :reversal,
      order: @order,
      original_journal: charge
    )
    Journal::Entry.create!(journal: invalid_reversal, account: @user_account, amount_cents: 900)
    Journal::Entry.create!(journal: invalid_reversal, account: @platform_account, amount_cents: -900)

    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents

    assert_no_difference "Journal.where(kind: 'reversal').count" do
      assert_raises(Order::ReconciliationRequired) do
        @order.cancel
      end
    end

    assert_equal "completed", @order.reload.state
    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents
  end

  test "complete on completed order is idempotent" do
    assert_equal :completed, @order.complete

    assert_no_difference "Journal.where(kind: 'charge').count" do
      assert_no_difference "Journal::Entry.count" do
        assert_equal :already_completed, @order.complete
      end
    end

    assert_equal "completed", @order.reload.state
    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents
  end

  test "complete on completed order without charge raises reconciliation required" do
    completed_order = Order.create!(user: @user, state: :completed, total_amount_cents: 1000)

    assert_no_difference "Journal.count" do
      assert_raises(Order::ReconciliationRequired) do
        completed_order.complete
      end
    end

    assert_equal "completed", completed_order.reload.state
  end

  test "complete on completed order with invalid charge raises reconciliation required" do
    completed_order = Order.create!(user: @user, state: :completed, total_amount_cents: 1000)
    Journal.post(
      kind: :charge,
      order: completed_order,
      lines: [
        { account_id: @user_account.id, amount_cents: -900 },
        { account_id: @platform_account.id, amount_cents: 900 }
      ]
    )

    assert_raises(Order::ReconciliationRequired) do
      completed_order.complete
    end

    assert_equal "completed", completed_order.reload.state
  end

  test "cancel on cancelled order is idempotent" do
    assert_equal :cancelled, @order.cancel

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_equal :already_cancelled, @order.cancel
      end
    end

    assert_equal "cancelled", @order.reload.state
    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end
end
