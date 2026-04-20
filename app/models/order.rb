class Order < ApplicationRecord
  class AlreadyCharged < StandardError; end
  class ChargeNotFound < StandardError; end
  class InsufficientFunds < StandardError; end
  class InvalidTransition < StandardError; end

  belongs_to :user

  enum :state, %w[pending completed cancelled].index_by(&:itself), default: :pending, validate: true

  validates :total_amount_cents, numericality: {greater_than: 0, only_integer: true}

  def complete
    transaction do
      lock!

      unless may_complete?
        raise InvalidTransition, "Invalid transition: #{state} -> completed"
      end

      charge
      update!(state: :completed)
    end
  end

  def cancel
    transaction do
      lock!

      unless may_cancel?
        raise InvalidTransition, "Invalid transition: #{state} -> cancelled"
      end

      reverse_charge if completed?
      update!(state: :cancelled)
    end
  end

  def may_complete?
    pending?
  end

  def may_cancel?
    pending? || completed?
  end

  private

  def charge
    user_account_id = user.account.id
    platform_account_id = Account.platform.id

      Journal.post(
        kind: :charge,
        order: self,
        lines: [
          {account_id: user_account_id, amount_cents: -total_amount_cents},
          {account_id: platform_account_id, amount_cents: total_amount_cents}
        ]
      )
  rescue Journal::InsufficientFunds => e
    raise InsufficientFunds, e.message
  rescue ActiveRecord::RecordNotUnique
    raise AlreadyCharged, "Charge already posted for order_id=#{id}"
  end

  def reverse_charge
    charge = Journal.find_by(order_id: id, kind: :charge)
    raise ChargeNotFound, "Charge not found for order_id=#{id}" if charge.blank?

    Journal.post(
      kind: :reversal,
      order: self,
      original_journal: charge,
      lines: charge.entries.map { |e| {account_id: e.account_id, amount_cents: -e.amount_cents} }
    )
  rescue ActiveRecord::RecordNotUnique
    raise StandardError, "Reversal already posted for order_id=#{id}"
  end
end
