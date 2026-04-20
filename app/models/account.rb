class Account < ApplicationRecord
  belongs_to :user, optional: true

  enum :kind, %w[external platform user].index_by(&:itself), validate: true

  validates :user_id, presence: true, if: :user?
  validates :user_id, absence: true, unless: :user?
  validates :balance_cents, presence: true
  validates :balance_cents, numericality: {greater_than_or_equal_to: 0}, if: :user?
  validates :balance_cents, numericality: {less_than_or_equal_to: 0}, if: :external?


  # TODO: post top_up if user
end
