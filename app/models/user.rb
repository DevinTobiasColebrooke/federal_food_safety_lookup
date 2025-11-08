class User < ApplicationRecord
    has_secure_password

  # Associations
  has_many :notes, dependent: :destroy

  # Validations (Phase 4.1, P3)
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 6 }, if: :password_digest_changed?
end
