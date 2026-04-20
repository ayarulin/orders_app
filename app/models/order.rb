class Order < ApplicationRecord
  belongs_to :user

  enum :state, %w[pending completed cancelled].index_by(&:itself), default: :pending, validate: true

  validates :total_amount_cents, numericality: { greater_than: 0, only_integer: true }

  def complete!
    raise_invalid_transition!(:completed) unless may_complete?
    # TODO: post charge

    transaction do
      update!(state: :completed)
    end
  end

  def cancel!
    raise_invalid_transition!(:cancelled) unless may_cancel?
    # TODO: post reversal

    transaction do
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

  def raise_invalid_transition!(target_state)
    raise StandardError, "Invalid transition: #{state} -> #{target_state}"
  end
end
