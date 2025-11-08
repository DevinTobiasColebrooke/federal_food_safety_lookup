class OllamaEmbeddingService
  # Uses the DTO defined in Phase 3.2
  SemanticQueryVector = ::SemanticQueryVector

  def initialize
    @base_url = Rails.application.credentials.dig(:development, :ollama_base_url)
    # Hardcode model name to bypass configuration loading issue
    @model = 'nomic-embed-text:latest'

    # Safety Check: Must have a URL to proceed.
    if @base_url.blank?
      raise "Ollama base URL is missing from credentials."
    end

    @http_client = Faraday.new(url: @base_url) do |f|
      f.request :json
      f.response :json, content_type: /\bjson$/
      f.adapter Faraday.default_adapter
    end
  end

  # Contract: generate_embedding(text: String) -> SemanticQueryVector (Phase 3.1)
  def generate_embedding(text)
    Rails.logger.info "Ollama: Generating embedding for text."

    payload = {
      model: @model,
      prompt: text,
      options: {}
    }

    response = @http_client.post('/api/embeddings', payload)

    unless response.success?
      Rails.logger.error "Ollama Embedding failed: #{response.status} - #{response.body}"
      raise "Embedding service failed with status #{response.status}."
    end

    # Safely ensure the response body is a Hash.
    parsed_body = response.body.is_a?(Hash) ? response.body : JSON.parse(response.body)

    embedding = parsed_body['embedding']

    unless embedding.is_a?(Array) && embedding.any?
      Rails.logger.error "Embedding failed to return a valid vector array."
      raise "Embedding service failed to return a vector."
    end

    # Return the required Value Object
    SemanticQueryVector.new(vector_array: embedding)

  rescue Faraday::ConnectionFailed => e
    Rails.logger.error "Ollama Connection Failed during embedding: #{e.message}"
    raise "Ollama Connection Failed"
  rescue StandardError => e
    Rails.logger.error "Ollama Embedding error: #{e.message}"
    raise
  end

  # Contract: generate_query_embedding(query: String) -> SemanticQueryVector (Phase 3.1)
  # This method is the same as the above, but kept separate for clarity in the contract.
  alias generate_query_embedding generate_embedding
end
