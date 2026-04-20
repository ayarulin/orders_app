require "test_helper"

class OrdersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @order = orders(:order_one)
    @user_account = accounts(:charlie_user)
    @platform_account = accounts(:platform)
  end

  test "should complete and cancel order" do
    assert_equal "pending", @order.state

    post complete_order_url(@order)
    assert_redirected_to root_url
    assert_equal "completed", @order.reload.state

    post cancel_order_url(@order)
    assert_redirected_to root_url
    assert_equal "cancelled", @order.reload.state
  end
end
