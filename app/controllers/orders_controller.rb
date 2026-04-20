class OrdersController < ApplicationController
  before_action :set_order

  rescue_from Order::InvalidTransition,
    Order::InsufficientFunds,
    Order::AlreadyCharged,
    Order::ChargeNotFound,
    with: :handle_order_error

  def complete
    @order.complete
    redirect_to root_path, notice: "Order ##{@order.id} completed."
  end

  def cancel
    @order.cancel
    redirect_to root_path, notice: "Order ##{@order.id} cancelled."
  end

  private

  def set_order
    @order = Order.find(params.expect(:id))
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path, alert: "Order not found"
  end

  def handle_order_error(error)
    redirect_to root_path, alert: error.message
  end
end
