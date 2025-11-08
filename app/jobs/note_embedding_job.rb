class NoteEmbeddingJob < ApplicationJob
  # Job will retry on external service errors
  retry_on StandardError, attempts: 5

  # We use the service objects defined previously

  def perform(note_id)
    note = Note.find(note_id)
    # Only process notes that are currently pending
    return unless note.embedding_pending?

    # 1. Initialize Services
    summary_service = GeminiTextGenerationService.new
    embedding_service = OllamaEmbeddingService.new
    food_search_service = UsdaFoodSearchService.new

    ActiveRecord::Base.transaction do
      # 2. Fetch Food Details (Uses Solid Cache - P2)
      # Returns a Hash with string keys or nil if fetch failed.
      food_data = food_search_service.fetch_details(note.food_fdc_id)

      Rails.logger.debug "NoteEmbeddingJob Debug: FDC ID #{note.food_fdc_id}. Food data class: #{food_data.class}. Blank? #{food_data.blank?}"

      # CORE FIX: If the fundamental data is missing (nil), mark the note as failed and stop immediately.
      if food_data.blank?
        Rails.logger.error "PERMANENT DATA ERROR: Food details for FDC ID: #{note.food_fdc_id} are nil or missing. Marking note as failed."
        note.update!(embedding_status: :failed)
        return # Stop execution of the job immediately.
      end

      # 3. Generate Summary and Title
      # This is now highly resilient thanks to the service refactor.
      summary_result = summary_service.generate_summary(food_data, note.content)
      summary_text = summary_result[:summary]
      title = summary_result[:title]

      # We now rely on the service to raise if content is empty or the connection fails.

      # 4. Generate Vector Embedding
      # The embedding is generated from the generated summary text.
      vector_dto = embedding_service.generate_embedding(summary_text)

      # 5. Final Database Update
      note.update!(
        title: title,
        ai_summary: summary_text, # Store AI summary here
        # We leave 'content' (user input) untouched
        embedding: vector_dto.to_a, # pgvector expects a Ruby Array
        embedding_status: :completed
      )

      Rails.logger.info "Note #{note.id} embedding completed and broadcasted."
    end

  rescue StandardError => e
    # This block handles exceptions from the services (Connection Failed, Content Error, etc.)
    Rails.logger.error "NoteEmbeddingJob failed for Note ID #{note_id}: #{e.message}"

    # If the error is permanent (like content missing, or bad AI output), we don't want retries.
    if e.message.start_with?("GeminiContentError:")
      note&.update(embedding_status: :failed) if note&.embedding_pending?
      Rails.logger.warn "Job failed permanently due to AI content error."
      return # Do not re-raise/retry
    end

    # For other transient errors (like connection failure), update status and re-raise for retry.
    note&.update(embedding_status: :failed) if note&.embedding_pending?
    raise
  end
end
