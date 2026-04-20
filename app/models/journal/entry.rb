class Journal::Entry < ApplicationRecord
  belongs_to :journal
  belongs_to :account

  validates :amount_cents, presence: true
  validates :amount_cents, numericality: { only_integer: true }
end
