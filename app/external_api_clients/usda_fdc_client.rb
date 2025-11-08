class UsdaFdcClient
  # Base URL for the FDC API v1 (correct endpoint)
  BASE_URL = 'https://api.nal.usda.gov/fdc/v1'

  # Add reasonable timeouts (e.g., 5 seconds for connect, 30 seconds for read)
  CONNECT_TIMEOUT = 5
  READ_TIMEOUT = 30

  def initialize
    # Load API key from credentials (Phase 2.1)
    @api_key = Rails.application.credentials.dig(:development, :usda_fdc_api_key)

    if @api_key.blank?
      raise "FATAL: USDA FDC API key is missing."
    end

    # Initialize Faraday with explicit timeouts
    @http_client = Faraday.new(url: BASE_URL) do |f|
      f.request :url_encoded  # This handles form parameters properly
      f.response :json, content_type: /\bjson$/
      f.adapter Faraday.default_adapter

      # Add timeouts here
      f.options.timeout = READ_TIMEOUT
      f.options.open_timeout = CONNECT_TIMEOUT
    end
  end

  # Fetches minimal food details for search results
  # Used by UsdaFoodSearchService#execute_search
  def search_foods(query)
    Rails.logger.info "USDA FDC: Searching foods with query: '#{query}'"

    # Build the URL with query parameter
    url = "foods/search?api_key=#{@api_key}"

    response = @http_client.post(url) do |req|
      req.headers['Content-Type'] = 'application/json'
      req.body = {
        query: query,
        pageSize: 25,
        dataType: ['Branded', 'SR Legacy']
      }.to_json  # Manually convert to JSON
    end

    unless response.success?
      Rails.logger.error "USDA Search failed: #{response.status} - #{response.body}"
      raise "USDA API Search failed."
    end

    # The response structure is: { foods: [...], totalHits: ..., currentPage: ..., totalPages: ... }
    # We need to extract the 'foods' array
    foods_array = response.body.fetch('foods', [])

    Rails.logger.info "USDA FDC: Found #{foods_array.length} foods"

    # Map the raw results to the FoodSearchResult DTOs
    # Based on the SearchResultFood schema
    # Filter out any foods with missing required fields
    results = []
    foods_array.each_with_index do |food, index|
      begin
        # Skip if any required field is nil
        if food['fdcId'].nil? || food['description'].nil?
          Rails.logger.warn "USDA FDC: Skipping food at index #{index} - missing required fields"
          next
        end

        result = FoodSearchResult.new(
          fdc_id: food['fdcId'].to_i,
          description: food['description'].to_s,
          data_type: (food['dataType'] || 'Unknown').to_s
        )
        results << result
      rescue => e
        Rails.logger.error "USDA FDC: Error processing food at index #{index}: #{e.message}"
        Rails.logger.error "USDA FDC: Food data: #{food.inspect}"
        raise
      end
    end

    Rails.logger.info "USDA FDC: Successfully processed #{results.length} foods"
    results
  end

  # Fetches comprehensive details for a single food item
  # Used by UsdaFoodSearchService#fetch_details (for the NoteEmbeddingJob)
  def get_food_details(fdc_id)
    Rails.logger.info "USDA FDC: Getting details for FDC ID: #{fdc_id}"

    # Build URL - using format=full to get all nutrient data
    url = "food/#{fdc_id}?api_key=#{@api_key}&format=full"

    response = @http_client.get(url)

    unless response.success?
      Rails.logger.error "USDA Detail fetch failed: #{response.status} - #{response.body}"
      return nil
    end

    data = response.body

    # === DEBUGGING: Log the entire response ===
    Rails.logger.debug "=" * 80
    Rails.logger.debug "USDA FDC: FULL API RESPONSE FOR FDC ID #{fdc_id}"
    Rails.logger.debug "=" * 80
    Rails.logger.debug JSON.pretty_generate(data)
    Rails.logger.debug "=" * 80
    # === END DEBUGGING ===

    Rails.logger.info "USDA FDC: Response dataType: #{data['dataType']}"
    Rails.logger.info "USDA FDC: Response keys: #{data.keys.sort.inspect}"

    food_nutrients = data.fetch('foodNutrients', [])
    Rails.logger.info "USDA FDC: foodNutrients array length: #{food_nutrients.length}"

    # Log first nutrient structure for debugging
    if food_nutrients.any?
      Rails.logger.info "USDA FDC: First nutrient raw data:"
      Rails.logger.info JSON.pretty_generate(food_nutrients.first)

      # Log a few more nutrients if available
      if food_nutrients.length > 1
        Rails.logger.info "USDA FDC: Second nutrient raw data:"
        Rails.logger.info JSON.pretty_generate(food_nutrients[1])
      end

      if food_nutrients.length > 2
        Rails.logger.info "USDA FDC: Third nutrient raw data:"
        Rails.logger.info JSON.pretty_generate(food_nutrients[2])
      end
    else
      Rails.logger.warn "USDA FDC: foodNutrients array is EMPTY!"
    end

    # Transform nutrients according to the FoodNutrient schema
    # The structure is: { nutrient: { name: "...", unitName: "..." }, amount: 0.53 }
    nutrients = food_nutrients.map do |fn|
      # The nutrient details are nested in the 'nutrient' object
      nutrient_obj = fn['nutrient']

      # Skip if no nutrient object
      if nutrient_obj.nil?
        Rails.logger.warn "USDA FDC: Nutrient object is nil for entry: #{fn.inspect}"
        next
      end

      nutrient_name = nutrient_obj['name']
      nutrient_unit = nutrient_obj['unitName']
      nutrient_amount = fn['amount']

      # Skip if missing required fields
      if nutrient_name.blank?
        Rails.logger.warn "USDA FDC: Nutrient name is blank for entry: #{fn.inspect}"
        next
      end

      {
        name: nutrient_name.to_s,
        amount: (nutrient_amount || 0).to_f,
        unit_name: (nutrient_unit || '').to_s
      }
    end.compact # Remove nil entries

    Rails.logger.info "USDA FDC: Successfully processed #{nutrients.length} nutrients"

    # Log first few processed nutrients
    nutrients.first(5).each_with_index do |n, idx|
      Rails.logger.info "USDA FDC: Processed Nutrient #{idx + 1}: #{n[:name]} = #{n[:amount]} #{n[:unit_name]}"
    end

    # Get ingredients - different fields depending on food type
    ingredients = data['ingredients'].to_s.presence ||
                  data['ingredientStatement'].to_s.presence

    Rails.logger.info "USDA FDC: Ingredients present: #{ingredients.present?}"
    if ingredients.present?
      Rails.logger.info "USDA FDC: Ingredients (first 200 chars): #{ingredients[0..200]}"
    end

    # Transform raw API response into the FoodDetailData DTO
    result = FoodDetailData.new(
      fdc_id: data['fdcId'].to_i,
      description: data['description'].to_s,
      nutrients: nutrients,
      ingredients: ingredients
    )

    Rails.logger.info "USDA FDC: Created FoodDetailData with #{result.nutrients.length} nutrients"

    result
  end
end
