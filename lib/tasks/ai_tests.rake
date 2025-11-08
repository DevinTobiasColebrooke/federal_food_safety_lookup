namespace :ai do
  desc "Manually performs NoteEmbeddingJob for a specific Note ID"
  task :run_embedding, [:note_id] => :environment do |t, args|
    # Set logger to immediately output debug messages during the test
    original_logger_level = Rails.logger.level
    Rails.logger.level = :debug

    note_id = args[:note_id].to_i
    if note_id.zero?
      puts "Usage: bundle exec rake ai:run_embedding[<NOTE_ID>]"
      next
    end

    puts "--- Starting NoteEmbeddingJob for Note ID: #{note_id} ---"

    begin
      note = Note.find_by(id: note_id)

      unless note
        puts "Error: Note with ID #{note_id} not found."
        next
      end

      # 1. Reset status if it's failed, so the job can run.
      if note.embedding_failed?
        puts "Note status is 'failed'. Resetting to 'pending' for retry..."
        note.update!(embedding_status: :pending)
      end

      # --- ISOLATED SERVICE DEBUG START (Gemini) ---
      puts "\n--- DEBUG: Testing GeminiTextGenerationService Direct Call ---"
      service = GeminiTextGenerationService.new
      food_data = UsdaFoodSearchService.new.fetch_details(note.food_fdc_id)

      # Now fetching API key from the initialized service instance
      api_key = service.instance_variable_get(:@api_key)
      model = GeminiTextGenerationService::MODEL

      if food_data.blank?
        puts "FATAL: Food data missing. Cannot run direct service test."
        raise "Missing Food Data"
      end

      # Manually reconstruct the message payload based on the logic inside the service
      contents = service.send(:build_contents, food_data, note.content)

      payload = {
        contents: contents
      }

      # Perform the raw POST request using Faraday
      url = "models/#{model}:generateContent?key=#{api_key}"
      raw_response = service.instance_variable_get(:@http_client).post(url, payload)

      puts "\n--- RAW RESPONSE FROM GEMINI ---"
      puts "Status: **#{raw_response.status}**"
      puts "Success? #{raw_response.success?}"
      puts "Headers: #{raw_response.headers.to_h.slice('content-type', 'connection')}"

      # Print the body as a string to check for malformed JSON or unexpected errors
      puts "Body (Raw String):"
      puts raw_response.body.to_s.truncate(500)
      puts "----------------------------------"

      # Now, try to parse the body using JSON.parse
      begin
        parsed = JSON.parse(raw_response.body.to_s)
        puts "Body (Parsed Hash):"

        # Attempt to extract the content
        content = parsed.dig('candidates', 0, 'content', 'parts', 0, 'text')

        if content.present?
          puts "Candidates Found: YES"
          puts "Extracted Content (Should Not Be Nil):"
          puts content.to_s.truncate(100)
        else
          # If no content, print the full response for error analysis
          puts JSON.pretty_generate(parsed)
        end


      rescue JSON::ParserError => parse_error
        puts "\n**CRITICAL ERROR: JSON Parsing Failed!**"
        puts "Error Message: #{parse_error.message}"
      end

      # --- ISOLATED SERVICE DEBUG END ---

      puts "\n--- Continuing to perform NoteEmbeddingJob (This is expected to fail or succeed) ---"
      # 2. Run the job immediately (perform_now)
      NoteEmbeddingJob.perform_now(note.id)

      # 3. Check final status
      note.reload
      puts "\n--- Job Finished. Final Status for Note ID #{note.id} ---"
      puts "Title: #{note.title.presence || 'N/A'}"
      puts "Status: **#{note.embedding_status.upcase}**"
      puts "Summary: #{note.ai_summary&.truncate(100) || 'N/A (Summary generation failed)'}"

    rescue => e
      puts "\n--- Job Execution HALTED by Exception ---"
      puts "Error: **#{e.message}**"
      puts "Backtrace snippet:"
      puts e.backtrace.first(5).join("\n")
    ensure
      # Restore original logger level
      Rails.logger.level = original_logger_level
    end
  end
end
