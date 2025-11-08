class Note < ApplicationRecord
  # --- Turbo Streams (P6.2) ---
  # Ensures that when a note is updated (e.g., by NoteEmbeddingJob),
  # the change is immediately pushed to connected clients via ActionCable.
  broadcasts_refreshes

  # --- Associations ---
  belongs_to :user

  # --- Enums (Phase 4.4) ---
  enum :embedding_status, { pending: 0, completed: 1, failed: 2 }, prefix: :embedding

  # --- Real-time Hotwire Hook (Phase 4.4) ---
  # Broadcasts a refresh to clients when the record is created, updated, or destroyed.
  # Note: The broadcasting key needs to be generic (like 'notes') or based on a specific record (like note)
  # For now, we rely on the default GID broadcasting behavior of broadcasts_refreshes.

  # --- Validations (Phase 4.4, P3) ---
  # User content must be present on creation
  validates :content, presence: true

  # AI fields are validated only after the job completes
  validates :title, presence: true, if: :embedding_completed?
  validates :ai_summary, presence: true, if: :embedding_completed?

  validates :food_fdc_id, numericality: { only_integer: true }, allow_nil: true

  # Ensure the note starts in a pending state upon creation
  after_initialize :set_default_status, if: :new_record?

  # --- Scopes ---
  scope :completed, -> { where(embedding_status: :completed) }

  # --- Custom Methods ---

  # Check if the note is ready for semantic search
  # Semantic search should rely on the AI summary/title stored in the embedding
  def ready_for_search?
    embedding_completed? && embedding.present?
  end

  private

  def set_default_status
    self.embedding_status ||= :pending
  end
end
