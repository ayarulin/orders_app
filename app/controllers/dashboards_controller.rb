class DashboardsController < ApplicationController
  def show
    @users = User.active.includes(:account).order(:id)
    @orders = Order.includes(:user).order(created_at: :desc).limit(50)
    @platform_account = Account.platform
  end
end
