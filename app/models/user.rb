class User < ApplicationRecord
  validates :name, presence: true

  has_many :orders

  scope :active, -> { where(deleted_at: nil) }

  def archive!
    update!(deleted_at: Time.current)
  end

  def archived?
    deleted_at.present?
  end
end
