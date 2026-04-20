require "test_helper"

class JournalTest < ActiveSupport::TestCase
  setup do
    @platform_account = Account.platform
    @external_account = Account.external

    @user = User.create!(name: "Journal User")
    @user_account = @user.account

    @platform_account.update!(balance_cents: 0)
    @external_account.update!(balance_cents: 0)
    @user_account.update!(balance_cents: 2000)

    @order = Order.create!(user: @user, total_amount_cents: 1000, state: :pending)
  end

  test "post posts a balanced charge and updates cached balances" do
    assert_difference "Journal.count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        journal = Journal.post(
          kind: :charge,
          order: @order,
          lines: [
            { account_id: @user_account.id, amount_cents: -@order.total_amount_cents },
            { account_id: @platform_account.id, amount_cents: @order.total_amount_cents }
          ]
        )

        assert journal.charge?
        assert_equal @order.id, journal.order_id
        assert_nil journal.original_journal_id
      end
    end

    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents
    assert_equal 0, @external_account.reload.balance_cents
  end

  test "post rejects unbalanced lines" do
    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Journal::UnbalancedLines) do
          Journal.post(
            kind: :charge,
            order: @order,
            lines: [
              { account_id: @user_account.id, amount_cents: -1000 },
              { account_id: @platform_account.id, amount_cents: 999 }
            ]
          )
        end
      end
    end
  end

  test "post rejects a charge that would make a user account negative" do
    @user_account.update!(balance_cents: 500)

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Journal::InsufficientFunds) do
          Journal.post(
            kind: :charge,
            order: @order,
            lines: [
              { account_id: @user_account.id, amount_cents: -@order.total_amount_cents },
              { account_id: @platform_account.id, amount_cents: @order.total_amount_cents }
            ]
          )
        end
      end
    end

    assert_equal 500, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "post rejects invalid lines input" do
    assert_raises(Journal::InvalidLines) { Journal.post(kind: :top_up, lines: nil) }
    assert_raises(Journal::InvalidLines) { Journal.post(kind: :top_up, lines: "not an array") }
    assert_raises(Journal::InvalidLines) { Journal.post(kind: :top_up, lines: []) }
  end

  test "post rejects lines with missing keys" do
    assert_raises(Journal::InvalidLines) do
      Journal.post(
        kind: :top_up,
        lines: [
          { amount_cents: 100 }
        ]
      )
    end

    assert_raises(Journal::InvalidLines) do
      Journal.post(
        kind: :top_up,
        lines: [
          { account_id: @user_account.id }
        ]
      )
    end
  end

  test "post rejects lines with wrong types" do
    assert_raises(Journal::InvalidLines) do
      Journal.post(
        kind: :top_up,
        lines: [
          { account_id: "#{@user_account.id}", amount_cents: 100 },
          { account_id: @external_account.id, amount_cents: -100 }
        ]
      )
    end

    assert_raises(Journal::InvalidLines) do
      Journal.post(
        kind: :top_up,
        lines: [
          { account_id: @user_account.id, amount_cents: "100" },
          { account_id: @external_account.id, amount_cents: -100 }
        ]
      )
    end
  end

  test "post rejects unknown account ids" do
    missing_id = Account.maximum(:id).to_i + 10_000

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Journal::InvalidLines) do
          Journal.post(
            kind: :top_up,
            lines: [
              { account_id: @user_account.id, amount_cents: 100 },
              { account_id: missing_id, amount_cents: -100 }
            ]
          )
        end
      end
    end
  end

  test "post rejects external accounts going positive" do
    @external_account.update!(balance_cents: 0)

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Journal::InvalidLines) do
          Journal.post(
            kind: :top_up,
            lines: [
              { account_id: @external_account.id, amount_cents: 100 },
              { account_id: @platform_account.id, amount_cents: -100 }
            ]
          )
        end
      end
    end

    assert_equal 0, @external_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end

  test "post aggregates multiple lines for the same account" do
    @user_account.update!(balance_cents: 2000)

    assert_difference "Journal.count", +1 do
      assert_difference "Journal::Entry.count", +3 do
        Journal.post(
          kind: :charge,
          order: @order,
          lines: [
            { account_id: @user_account.id, amount_cents: -600 },
            { account_id: @user_account.id, amount_cents: -400 },
            { account_id: @platform_account.id, amount_cents: 1000 }
          ]
        )
      end
    end

    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents
  end

  test "post rejects aggregated lines that would make a user account negative" do
    @user_account.update!(balance_cents: 500)

    assert_no_difference "Journal.count" do
      assert_no_difference "Journal::Entry.count" do
        assert_raises(Journal::InsufficientFunds) do
          Journal.post(
            kind: :charge,
            order: @order,
            lines: [
              { account_id: @user_account.id, amount_cents: -400 },
              { account_id: @user_account.id, amount_cents: -200 },
              { account_id: @platform_account.id, amount_cents: 600 }
            ]
          )
        end
      end
    end

    assert_equal 500, @user_account.reload.balance_cents
  end

  test "post rejects charge without order" do
    assert_no_difference "Journal.count" do
      assert_raises(ActiveRecord::RecordInvalid) do
        Journal.post(
          kind: :charge,
          lines: [
            { account_id: @user_account.id, amount_cents: -100 },
            { account_id: @platform_account.id, amount_cents: 100 }
          ]
        )
      end
    end
  end

  test "post rejects top_up with order" do
    assert_no_difference "Journal.count" do
      assert_raises(ActiveRecord::RecordInvalid) do
        Journal.post(
          kind: :top_up,
          order: @order,
          lines: [
            { account_id: @user_account.id, amount_cents: 100 },
            { account_id: @external_account.id, amount_cents: -100 }
          ]
        )
      end
    end
  end

  test "post rejects reversal with non-charge original journal" do
    top_up = Journal.post(
      kind: :top_up,
      lines: [
        { account_id: @user_account.id, amount_cents: 100 },
        { account_id: @external_account.id, amount_cents: -100 }
      ]
    )

    assert_raises(ActiveRecord::RecordInvalid) do
      Journal.post(
        kind: :reversal,
        order: @order,
        original_journal: top_up,
        lines: [
          { account_id: @user_account.id, amount_cents: -100 },
          { account_id: @external_account.id, amount_cents: 100 }
        ]
      )
    end
  end

  test "post rejects reversal when order does not match original journal order" do
    charge = Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -1000 },
        { account_id: @platform_account.id, amount_cents: 1000 }
      ]
    )

    other_order = Order.create!(user: @user, total_amount_cents: 1000, state: :pending)

    assert_raises(ActiveRecord::RecordInvalid) do
      Journal.post(
        kind: :reversal,
        order: other_order,
        original_journal: charge,
        lines: charge.entries.map { |e| { account_id: e.account_id, amount_cents: -e.amount_cents } }
      )
    end
  end

  test "post posts a top_up and updates balances" do
    @external_account.update!(balance_cents: 0)
    @user_account.update!(balance_cents: 0)

    assert_difference "Journal.where(kind: 'top_up').count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        journal = Journal.post(
          kind: :top_up,
          lines: [
            { account_id: @user_account.id, amount_cents: 500 },
            { account_id: @external_account.id, amount_cents: -500 }
          ]
        )

        assert journal.top_up?
        assert_nil journal.order_id
        assert_nil journal.original_journal_id
      end
    end

    assert_equal 500, @user_account.reload.balance_cents
    assert_equal(-500, @external_account.reload.balance_cents)
  end

  test "post posts a reversal and updates balances" do
    charge = Journal.post(
      kind: :charge,
      order: @order,
      lines: [
        { account_id: @user_account.id, amount_cents: -1000 },
        { account_id: @platform_account.id, amount_cents: 1000 }
      ]
    )

    assert_equal 1000, @user_account.reload.balance_cents
    assert_equal 1000, @platform_account.reload.balance_cents

    assert_difference "Journal.where(kind: 'reversal').count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        journal = Journal.post(
          kind: :reversal,
          order: @order,
          original_journal: charge,
          lines: charge.entries.map { |e| { account_id: e.account_id, amount_cents: -e.amount_cents } }
        )

        assert journal.reversal?
        assert_equal @order.id, journal.order_id
        assert_equal charge.id, journal.original_journal_id
      end
    end

    assert_equal 2000, @user_account.reload.balance_cents
    assert_equal 0, @platform_account.reload.balance_cents
  end
end
