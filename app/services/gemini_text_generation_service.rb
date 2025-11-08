class GeminiTextGenerationService
  BASE_URL = 'https://generativelanguage.googleapis.com/v1'
  MODEL = 'gemini-2.5-flash' # A suitable model for quick summarization

  def initialize
    # Load API key from credentials
    @api_key = Rails.application.credentials.dig(:development, :gemini_api_key)

    if @api_key.blank?
      raise "FATAL: Gemini API key is missing from credentials."
    end

    @http_client = Faraday.new(url: BASE_URL) do |f|
      f.request :json
      f.response :json, content_type: /\bjson$/
      f.adapter Faraday.default_adapter
    end
  end

  # Contract: generate_summary(food_data: Hash, user_note: String) -> Hash
  def generate_summary(food_data, user_note = nil)
    if food_data.blank? || food_data['description'].blank?
      Rails.logger.error "Gemini: Cannot generate summary, food_data is missing or incomplete."
      return { summary: "Error: Food details unavailable. Original note: #{user_note}", title: "Summary Failed" }
    end

    Rails.logger.info "Gemini: Generating summary for food_id: #{food_data['fdc_id']}"

    # 1. Build the content structure for the Gemini API
    contents = build_contents(food_data, user_note)

    # 2. Build the Payload
    payload = {
      contents: contents
    }

    # 3. Execute API Call
    url = "models/#{MODEL}:generateContent?key=#{@api_key}"
    response = @http_client.post(url, payload)

    unless response.success?
      Rails.logger.error "Gemini Generation failed: #{response.status} - #{response.body}"
      raise "Gemini service failed with status #{response.status}. Body: #{response.body}"
    end

    # 4. Process Response
    parsed_body = response.body.is_a?(Hash) ? response.body : JSON.parse(response.body)

    # Extract the generated text
    text = parsed_body.dig('candidates', 0, 'content', 'parts', 0, 'text').to_s.strip

    if text.blank?
       Rails.logger.error "Gemini returned empty or unreadable content. Raw response: #{parsed_body.inspect}"
       # Use a new specific error prefix for easy filtering in the job retry logic
       raise "GeminiContentError: Model returned empty or malformed content."
    end

    # Determine title (first line of summary or food description)
    # We strip the system prompt's instructions for the output format
    title = text.split("\n").first.truncate(100).strip.presence || food_data['description'].truncate(100)

    { summary: text, title: title }

  rescue Faraday::ConnectionFailed => e
    Rails.logger.error "Gemini Connection Failed: #{e.message}"
    raise "Gemini Connection Failed"
  rescue StandardError => e
    Rails.logger.error "Gemini Text Generation unexpected error: #{e.message}"
    raise
  end

  private

  def system_instruction(user_note)
    if user_note.present?
      "You are an expert food safety and nutrition analyst. Analyze the provided food details (nutrients and ingredients) and the User Observation below. Provide a concise, single-paragraph summary focusing on the key nutritional and safety-relevant characteristics, specifically addressing potential concerns or highlights raised in the user's note. The tone should be informative and factual. Do not include a title or introduction sentence about being an analyst."
    else
      "You are an expert food safety and nutrition analyst. Analyze the following food details (nutrients and ingredients) and provide a concise, single-paragraph summary of its key nutritional and safety-relevant characteristics. The tone should be informative and factual. Do not include a title or introduction sentence about being an analyst."
    end
  end

  def build_user_prompt(food_data, user_note)
    prompt = "Food Name: #{food_data['description']}\n\n"
    prompt += "User Observation/Note: #{user_note}\n\n" if user_note.present?
    prompt += "Ingredients: #{food_data['ingredients'] || 'Not listed'}\n\n"
    prompt += "Key Nutrients (Top 15):\n"

    Array(food_data['nutrients']).first(15).each do |nutrient|
      prompt += "- #{nutrient['name']}: #{nutrient['amount']} #{nutrient['unit_name']}\n"
    end
    prompt
  end

  def build_contents(food_data, user_note)
    # Combine the system instruction and user prompt into a single message
    combined_prompt = "#{system_instruction(user_note)}\n\n---\n\n#{build_user_prompt(food_data, user_note)}"

    # Structure required for the generateContent endpoint
    [{ role: "user", parts: [{ text: combined_prompt }] }]
  end
end
