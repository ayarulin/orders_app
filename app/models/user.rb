class User < ApplicationRecord
  validates :name, presence: true

  has_many :orders, dependent: :restrict_with_exception
  has_one :account, dependent: :restrict_with_exception

  after_create :create_account_for_user

  scope :active, -> { where(deleted_at: nil) }

  private

  def create_account_for_user
    Account.create!(kind: :user, user: self, balance_cents: 0)
  end
end
