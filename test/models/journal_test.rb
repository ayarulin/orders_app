require "test_helper"

class JournalTest < ActiveSupport::TestCase
  test "post! posts a balanced charge and updates cached balances" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    assert_difference("Journal.count", 1) do
      assert_difference("Journal::Entry.count", 2) do
        Journal.post(
          kind: :charge,
          order: order,
          lines: [
            { account_id: user_account.id, amount_cents: -order.total_amount_cents },
            { account_id: platform_account.id, amount_cents: order.total_amount_cents }
          ]
        )
      end
    end

    assert_equal 1000, user_account.reload.balance_cents
    assert_equal 1000, platform_account.reload.balance_cents
  end

  test "post! rejects unbalanced lines" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    assert_raises(Journal::UnbalancedLines) do
      Journal.post(
        kind: :charge,
        order: order,
        lines: [
          { account_id: user_account.id, amount_cents: -1000 },
          { account_id: platform_account.id, amount_cents: 999 }
        ]
      )
    end
  end

  test "post! rejects a charge that would make a user account negative" do
    order = orders(:order_one)
    user_account = accounts(:charlie_user)
    platform_account = accounts(:platform)

    user_account.update!(balance_cents: 500)

    assert_no_difference("Journal.count") do
      assert_no_difference("Journal::Entry.count") do
        assert_raises(Journal::InsufficientFunds) do
          Journal.post(
            kind: :charge,
            order: order,
            lines: [
              { account_id: user_account.id, amount_cents: -order.total_amount_cents },
              { account_id: platform_account.id, amount_cents: order.total_amount_cents }
            ]
          )
        end
      end
    end
  end
end
