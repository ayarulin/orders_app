class Journal < ApplicationRecord
  belongs_to :order, optional: true
  belongs_to :original_journal, class_name: "Journal", optional: true
  has_many :entries, class_name: "Journal::Entry"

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
