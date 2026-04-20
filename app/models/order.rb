class Order < ApplicationRecord
  class AlreadyCharged < StandardError; end
  class ChargeNotFound < StandardError; end
  class InsufficientFunds < StandardError; end
  class InvalidTransition < StandardError; end
  class ReconciliationRequired < StandardError; end

  belongs_to :user

  enum :state, %w[pending completed cancelled].index_by(&:itself), default: :pending, validate: true

  validates :total_amount_cents, numericality: { greater_than: 0, only_integer: true }

  def complete
    transaction do
      lock!

      charge_journal = Journal.find_by(order_id: id, kind: :charge)

      if completed?
        if charge_journal.blank?
          raise ReconciliationRequired, "Reconciliation required: completed order missing charge for order_id=#{id}"
        end

        verify_charge_journal!(charge_journal)
        verify_charge_not_reversed!(charge_journal)

        return :already_completed
      end

      unless pending?
        raise InvalidTransition, "Invalid transition: #{state} -> completed"
      end

      if charge_journal.present?
        verify_charge_journal!(charge_journal)
        verify_charge_not_reversed!(charge_journal)
        update!(state: :completed)
        return :reconciled
      end

      begin
        charge
      rescue AlreadyCharged
        charge_journal = Journal.find_by(order_id: id, kind: :charge)
        if charge_journal.blank?
          raise ReconciliationRequired, "Reconciliation required: pending order already charged but charge is missing for order_id=#{id}"
        end

        verify_charge_journal!(charge_journal)
        verify_charge_not_reversed!(charge_journal)

        update!(state: :completed)
        return :reconciled
      end

      update!(state: :completed)
      :completed
    end
  end

  def cancel
    transaction do
      lock!

      return :already_cancelled if cancelled?

      unless may_cancel?
        raise InvalidTransition, "Invalid transition: #{state} -> cancelled"
      end

      reverse_charge if completed?
      update!(state: :cancelled)
      :cancelled
    end
  end

  def may_complete?
    pending?
  end

  def may_cancel?
    pending? || completed?
  end

  private

  def verify_charge_journal!(charge_journal)
    unless charge_journal.charge? && charge_journal.order_id == id
      raise ReconciliationRequired, "Reconciliation required: invalid charge journal reference for order_id=#{id}"
    end

    user_account_id = user.account.id
    platform_account_id = Account.platform.id

    deltas_by_account_id = Hash.new(0)
    charge_journal.entries.each do |entry|
      deltas_by_account_id[entry.account_id] += entry.amount_cents
    end

    expected_accounts = [ user_account_id, platform_account_id ].sort
    actual_accounts = deltas_by_account_id.keys.sort

    if actual_accounts != expected_accounts
      raise ReconciliationRequired, "Reconciliation required: charge uses unexpected accounts for order_id=#{id}"
    end

    unless deltas_by_account_id[user_account_id] == -total_amount_cents &&
        deltas_by_account_id[platform_account_id] == total_amount_cents
      raise ReconciliationRequired, "Reconciliation required: charge amount mismatch for order_id=#{id}"
    end

    unless deltas_by_account_id.values.sum.zero?
      raise ReconciliationRequired, "Reconciliation required: unbalanced charge journal for order_id=#{id}"
    end
  end

  def charge
    user_account_id = user.account.id
    platform_account_id = Account.platform.id

    Journal.post(
      kind: :charge,
      order: self,
      lines: [
        { account_id: user_account_id, amount_cents: -total_amount_cents },
        { account_id: platform_account_id, amount_cents: total_amount_cents }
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

    existing_reversal = Journal.find_by(original_journal_id: charge.id, kind: :reversal)
    if existing_reversal.present?
      verify_reversal_journal!(charge, existing_reversal)
      return existing_reversal
    end

    Journal.post(
      kind: :reversal,
      order: self,
      original_journal: charge,
      lines: charge.entries.map { |e| { account_id: e.account_id, amount_cents: -e.amount_cents } }
    )
  rescue ActiveRecord::RecordNotUnique
    Journal.find_by!(original_journal_id: charge.id, kind: :reversal)
  end

  def verify_charge_not_reversed!(charge_journal)
    existing_reversal = Journal.find_by(original_journal_id: charge_journal.id, kind: :reversal)
    return if existing_reversal.blank?

    verify_reversal_journal!(charge_journal, existing_reversal)
    raise ReconciliationRequired, "Reconciliation required: charge already reversed for order_id=#{id}"
  end

  def verify_reversal_journal!(charge_journal, reversal_journal)
    unless reversal_journal.reversal? && reversal_journal.order_id == id && reversal_journal.original_journal_id == charge_journal.id
      raise ReconciliationRequired, "Reconciliation required: invalid reversal journal reference for order_id=#{id}"
    end

    charge_deltas_by_account_id = journal_deltas_by_account_id(charge_journal)
    reversal_deltas_by_account_id = journal_deltas_by_account_id(reversal_journal)

    unless charge_deltas_by_account_id.keys.sort == reversal_deltas_by_account_id.keys.sort
      raise ReconciliationRequired, "Reconciliation required: reversal uses unexpected accounts for order_id=#{id}"
    end

    charge_deltas_by_account_id.each do |account_id, amount_cents|
      unless reversal_deltas_by_account_id[account_id] == -amount_cents
        raise ReconciliationRequired, "Reconciliation required: reversal amount mismatch for order_id=#{id}"
      end
    end

    unless reversal_deltas_by_account_id.values.sum.zero?
      raise ReconciliationRequired, "Reconciliation required: unbalanced reversal journal for order_id=#{id}"
    end
  end

  def journal_deltas_by_account_id(journal)
    journal.entries.each_with_object(Hash.new(0)) do |entry, deltas_by_account_id|
      deltas_by_account_id[entry.account_id] += entry.amount_cents
    end
  end
end
