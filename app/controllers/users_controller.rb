class UsersController < ApplicationController
  before_action :set_user, only: [ :top_up, :place_order ]

  TOP_UP_AMOUNT_CENTS = 10_00
  ORDER_AMOUNT_CENTS = 10_00

  def new
    @user = User.new
  end

  def create
    @user = User.new(user_params)

    if @user.save
      redirect_to root_path, notice: "User was successfully created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def top_up
    @user.account.top_up(amount_cents: TOP_UP_AMOUNT_CENTS)

    redirect_to root_path, notice: "Topped up #{@user.name} by #{helpers.money_from_cents(TOP_UP_AMOUNT_CENTS)}."
  rescue Account::InvalidTopUp, Journal::InvalidLines => e
    redirect_to root_path, alert: e.message
  end

  def place_order
    order = Order.create!(user: @user, total_amount_cents: ORDER_AMOUNT_CENTS)
    redirect_to root_path, notice: "Order ##{order.id} placed for #{@user.name}."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to root_path, alert: e.record.errors.full_messages.to_sentence
  end

  private

  def set_user
    @user = User.active.find(params.expect(:id))
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path, alert: "User not found"
  end

  def user_params
    params.expect(user: [ :name ])
  end
end
