require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "top_up posts journal and updates balances" do
    user_account = accounts(:charlie_user)
    external_account = accounts(:external)

    assert_difference("Journal.where(kind: 'top_up').count", 1) do
      assert_difference("Journal::Entry.count", 2) do
        user_account.top_up(amount_cents: 500)
      end
    end

    assert_equal 2500, user_account.reload.balance_cents
    assert_equal(-2500, external_account.reload.balance_cents)
  end

  test "top_up rejects non-positive amount" do
    user_account = accounts(:charlie_user)

    assert_raises(Account::InvalidTopUp) { user_account.top_up(amount_cents: 0) }
    assert_raises(Account::InvalidTopUp) { user_account.top_up(amount_cents: -1) }
    assert_raises(Account::InvalidTopUp) { user_account.top_up(amount_cents: "100") }
  end

  test "top_up rejects non-user accounts" do
    platform_account = accounts(:platform)
    external_account = accounts(:external)

    assert_raises(Account::InvalidTopUp) { platform_account.top_up(amount_cents: 100) }
    assert_raises(Account::InvalidTopUp) { external_account.top_up(amount_cents: 100) }
  end
end
