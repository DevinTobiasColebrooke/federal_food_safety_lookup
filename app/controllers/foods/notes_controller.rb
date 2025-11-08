class Foods::NotesController < ApplicationController
  before_action :authenticate_user!

# POST /foods/:food_id/notes
  def create
    @fdc_id = params[:food_id].to_i

    # 1. Create the note with pending status
    @note = current_user.notes.build(note_params)
    @note.food_fdc_id = @fdc_id
    @note.embedding_status = :pending

    if @note.save
      # Phase 5: Enqueue the job for asynchronous background processing
      NoteEmbeddingJob.perform_later(@note.id)

      # Redirect immediately. The AI summary generation will update the page via Turbo Streams later.
      redirect_to food_path(@fdc_id), notice: "Note created. AI processing started in the background (Solid Queue)."
    else
      # If validation fails, redirect back with error
      redirect_to food_path(@fdc_id), alert: "Failed to create note: #{@note.errors.full_messages.join(', ')}"
    end
  end

private

  def note_params
    params.require(:note).permit(:content)
  end
end
