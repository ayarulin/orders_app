class Account < ApplicationRecord
  class InvalidTopUp < StandardError; end

  belongs_to :user, optional: true

  enum :kind, %w[external platform user].index_by(&:itself), validate: true

  validates :user_id, presence: true, if: :user?
  validates :user_id, absence: true, unless: :user?
  validates :balance_cents, presence: true
  validates :balance_cents, numericality: { greater_than_or_equal_to: 0 }, if: :user?
  validates :balance_cents, numericality: { less_than_or_equal_to: 0 }, if: :external?

  def self.platform
    find_by!(kind: :platform)
  end

  def self.external
    find_by!(kind: :external)
  end

  def top_up(amount_cents:)
    unless user?
      raise InvalidTopUp, "top_up is only allowed for user accounts"
    end

    unless amount_cents.is_a?(Integer) && amount_cents.positive?
      raise InvalidTopUp, "amount_cents must be a positive integer"
    end

    Journal.post(
      kind: :top_up,
      lines: [
        { account_id: id, amount_cents: amount_cents },
        { account_id: Account.external.id, amount_cents: -amount_cents }
      ]
    )
  end
end
