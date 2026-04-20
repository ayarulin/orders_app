require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:charlie)
    @user_account = accounts(:charlie_user)
    @external_account = accounts(:external)
  end

  test "should get new" do
    get new_user_url
    assert_response :success
  end

  test "should create user" do
    assert_difference("User.count") do
      post users_url, params: { user: { name: @user.name } }
    end

    assert_redirected_to root_url
  end

  test "should top up user account" do
    assert_equal 2000, @user_account.balance_cents
    assert_equal(-2000, @external_account.balance_cents)

    post top_up_user_url(@user)
    assert_redirected_to root_url

    assert_equal 3000, @user_account.reload.balance_cents
    assert_equal(-3000, @external_account.reload.balance_cents)
  end

  test "should place order" do
    assert_difference("Order.count", +1) do
      post place_order_user_url(@user)
    end

    assert_redirected_to root_url
    assert_equal @user.id, Order.last.user_id
    assert_equal 1000, Order.last.total_amount_cents
    assert_equal "pending", Order.last.state
  end
end
