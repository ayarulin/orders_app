require "test_helper"

class OrderTest < ActiveSupport::TestCase
  test "complete posts charge and moves state to completed" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    assert_equal "pending", order.state

    assert_difference("Journal.where(kind: 'charge').count", 1) do
      assert_difference("Journal::Entry.count", 2) do
        order.complete
      end
    end

    assert_equal "completed", order.reload.state
    assert_equal 1000, user_account.reload.balance_cents
    assert_equal 1000, platform_account.reload.balance_cents
  end

  test "cancel after completion posts reversal and moves state to cancelled" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    order.complete
    assert_equal "completed", order.reload.state

    assert_difference("Journal.where(kind: 'reversal').count", 1) do
      assert_difference("Journal::Entry.count", 2) do
        order.cancel
      end
    end

    assert_equal "cancelled", order.reload.state
    assert_equal 2000, user_account.reload.balance_cents
    assert_equal 0, platform_account.reload.balance_cents
  end

  test "complete fails with insufficient funds and does not post" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    user_account.update!(balance_cents: 500)

    assert_no_difference("Journal.where(kind: 'charge').count") do
      assert_no_difference("Journal::Entry.count") do
        assert_raises(Order::InsufficientFunds) do
          order.complete
        end
      end
    end

    assert_equal "pending", order.reload.state
    assert_equal 500, user_account.reload.balance_cents
    assert_equal 0, platform_account.reload.balance_cents
  end
end
