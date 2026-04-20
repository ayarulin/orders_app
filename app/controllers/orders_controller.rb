class OrdersController < ApplicationController
  before_action :set_order

  rescue_from Order::InvalidTransition,
    Order::InsufficientFunds,
    Order::AlreadyCharged,
    Order::ChargeNotFound,
    Order::ReconciliationRequired,
    with: :handle_order_error

  def complete
    outcome = @order.complete
    notice = case outcome
    when :already_completed
      "Order ##{@order.id} already completed."
    when :reconciled
      "Order ##{@order.id} completed (existing charge reconciled)."
    else
      "Order ##{@order.id} completed."
    end

    redirect_to root_path, notice: notice
  end

  def cancel
    outcome = @order.cancel
    notice = (outcome == :already_cancelled) ? "Order ##{@order.id} already cancelled." : "Order ##{@order.id} cancelled."

    redirect_to root_path, notice: notice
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
