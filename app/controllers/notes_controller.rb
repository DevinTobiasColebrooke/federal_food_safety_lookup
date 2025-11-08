class NotesController < ApplicationController
  before_action :authenticate_user!

  # GET /notes/semantic
  # Handles Workflow C: Semantic Search (P4, P6)
  def semantic_search
    query = params[:semantic_query].to_s.strip

    if query.blank?
      # If no query, clear the results frame
      render turbo_stream: turbo_stream.update("semantic_note_results", "") and return
    end

    begin
      # 1. Generate Query Embedding
      embedding_service = OllamaEmbeddingService.new
      # SemanticQueryVector DTO is returned
      query_vector_dto = embedding_service.generate_query_embedding(query)

      # 2. Execute Semantic Search (P4)
      query_object = NoteSearchQuery.new
      results = query_object.execute_semantic_search(query_vector_dto, current_user, params)

      # 3. Apply Pagy pagination (P6) - Using :offset paginator for ActiveRecord relations
      @pagy, @notes = pagy(:offset, results, limit: 10)

      # 4. Render Results to Turbo Frame (Phase 6.2)
      render turbo_stream: turbo_stream.update(
        "semantic_note_results",
        partial: "notes/semantic_results",
        locals: { notes: @notes, pagy: @pagy }
      )
    rescue StandardError => e
      Rails.logger.error "Semantic Search Failed: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      # Render an error message into the frame
      render turbo_stream: turbo_stream.update(
        "semantic_note_results",
        "<div class='p-4'><p class='text-red-500'>Search failed: #{e.message}. Check Ollama server connectivity.</p></div>"
      )
    end
  end

  # Standard actions (show, index) remain simple
  def index
    # Using :offset paginator for ActiveRecord relations
    @pagy, @notes = pagy(:offset, current_user.notes.order(created_at: :desc), limit: 20)
  end

  def show
    @note = current_user.notes.find(params[:id])
  end
end
