class Journal < ApplicationRecord
  class InvalidLines < StandardError; end
  class UnbalancedLines < StandardError; end
  class InsufficientFunds < StandardError; end

  belongs_to :order, optional: true
  belongs_to :original_journal, class_name: "Journal", optional: true
  has_many :entries, class_name: "Journal::Entry", dependent: :restrict_with_exception

  enum :kind, %w[top_up charge reversal].index_by(&:itself), validate: true

  with_options if: :top_up? do
    validates :order_id, absence: {message: "must be absent for top up"}
    validates :original_journal_id, absence: {message: "must be absent for top up"}
  end

  with_options if: :charge? do
    validates :order_id, presence: {message: "must be present for charge"}
    validates :original_journal_id, absence: {message: "must be absent for charge"}
  end

  with_options if: :reversal? do
    validates :order_id, presence: {message: "must be present for reversal"}
    validates :original_journal_id, presence: {message: "must be present for reversal"}

    validate :original_journal_must_be_charge_for_reversal
    validate :original_journal_order_must_match_for_reversal
  end

  def self.post(kind:, lines:, order: nil, original_journal: nil)
    kind = kind.to_s

    unless lines.is_a?(Array) && lines.any?
      raise InvalidLines, "lines must be a non-empty array"
    end

    normalized_lines = lines.map do |line|
      account_id = line.fetch(:account_id) { raise InvalidLines, "line account_id must be present" }
      amount_cents = line.fetch(:amount_cents) { raise InvalidLines, "line amount_cents must be present" }

      raise InvalidLines, "line account_id must be an integer" unless account_id.is_a?(Integer)
      raise InvalidLines, "line amount_cents must be an integer" unless amount_cents.is_a?(Integer)

      {account_id: account_id, amount_cents: amount_cents}
    end

    total_amount = normalized_lines.sum { |l| l[:amount_cents] }
    raise UnbalancedLines, "sum(amount_cents) must be 0" unless total_amount.zero?

    transaction do
      account_ids = normalized_lines.map { |l| l[:account_id] }.uniq.sort
      locked_accounts = Account
        .where(id: account_ids)
        .order(:id)
        .lock
        .to_a
        .index_by(&:id)

      if locked_accounts.size != account_ids.size
        missing_ids = account_ids - locked_accounts.keys
        raise InvalidLines, "unknown account ids: #{missing_ids.join(", ")}"
      end

      deltas_by_account_id = Hash.new(0)
      normalized_lines.each do |line|
        deltas_by_account_id[line[:account_id]] += line[:amount_cents]
      end

      deltas_by_account_id.each do |account_id, delta|
        account = locked_accounts.fetch(account_id)
        new_balance = account.balance_cents + delta

        if account.user? && new_balance < 0
          raise InsufficientFunds, "account_id=#{account_id} would go negative"
        end

        if account.external? && new_balance > 0
          raise InvalidLines, "external account_id=#{account_id} would go positive"
        end
      end

      journal = create!(kind: kind, order: order, original_journal: original_journal)

      normalized_lines.each do |line|
        Journal::Entry.create!(
          journal: journal,
          account: locked_accounts.fetch(line[:account_id]),
          amount_cents: line[:amount_cents]
        )
      end

      deltas_by_account_id.each do |account_id, delta|
        account = locked_accounts.fetch(account_id)
        account.update!(balance_cents: account.balance_cents + delta)
      end

      journal
    end
  end

  private

  def original_journal_must_be_charge_for_reversal
    return unless reversal?
    return if original_journal.blank?

    errors.add(:original_journal, "must reference a charge journal entry") unless original_journal.charge?
  end

  def original_journal_order_must_match_for_reversal
    return unless reversal?
    return if original_journal.blank? || order.blank?

    if original_journal.order_id != order_id
      errors.add(:original_journal, "must belong to the same order")
    end
  end
end
