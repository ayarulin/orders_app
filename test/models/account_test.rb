require "test_helper"

class AccountTest < ActiveSupport::TestCase
  setup do
    @external_account = Account.external
    @platform_account = Account.platform

    @external_account.update!(balance_cents: 0)
    @platform_account.update!(balance_cents: 0)

    @user = User.create!(name: "Account User")
    @user_account = @user.account
    @user_account.update!(balance_cents: 0)
  end

  test "top_up posts journal and updates balances" do
    assert_difference "Journal.where(kind: 'top_up').count", +1 do
      assert_difference "Journal::Entry.count", +2 do
        @user_account.top_up(amount_cents: 500)
      end
    end

    assert_equal 500, @user_account.reload.balance_cents
    assert_equal(-500, @external_account.reload.balance_cents)
  end

  test "top_up rejects non-positive amount" do
    assert_raises(Account::InvalidTopUp) { @user_account.top_up(amount_cents: 0) }
    assert_raises(Account::InvalidTopUp) { @user_account.top_up(amount_cents: -1) }
    assert_raises(Account::InvalidTopUp) { @user_account.top_up(amount_cents: "100") }
  end

  test "top_up rejects non-user accounts" do
    assert_raises(Account::InvalidTopUp) { @platform_account.top_up(amount_cents: 100) }
    assert_raises(Account::InvalidTopUp) { @external_account.top_up(amount_cents: 100) }
  end
end
