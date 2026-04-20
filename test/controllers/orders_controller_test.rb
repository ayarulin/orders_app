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

  test "should show already completed on repeated complete" do
    post complete_order_url(@order)
    assert_redirected_to root_url
    assert_equal "completed", @order.reload.state

    post complete_order_url(@order)
    assert_redirected_to root_url
    assert_equal "Order ##{@order.id} already completed.", flash[:notice]
  end

  test "should show already cancelled on repeated cancel" do
    post cancel_order_url(@order)
    assert_redirected_to root_url
    assert_equal "cancelled", @order.reload.state

    post cancel_order_url(@order)
    assert_redirected_to root_url
    assert_equal "Order ##{@order.id} already cancelled.", flash[:notice]
  end

  test "should alert when completed order misses charge" do
    completed_order = Order.create!(user: @order.user, state: :completed, total_amount_cents: @order.total_amount_cents)

    post complete_order_url(completed_order)
    assert_redirected_to root_url
    assert_match "Reconciliation required", flash[:alert]
  end
end
