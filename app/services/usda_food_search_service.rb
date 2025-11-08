class UsdaFoodSearchService
  def initialize
    @client = UsdaFdcClient.new
  end

  # Contract: Used by NoteEmbeddingJob to fetch comprehensive details
  # Implements Solid Cache (P2) for detail fetching.
  def fetch_details(fdc_id)
    cache_key = "food_detail_#{fdc_id}"

    # Caching (P2 - Solid Cache) is implemented here with a 48h TTL
    # The cache should store the result of the DTO's to_h method for easy data handling

    result = Rails.cache.fetch(cache_key, expires_in: 48.hours) do
      Rails.logger.info "Cache Miss: Fetching food details for FDC ID: #{fdc_id} from USDA API."

      details_dto = @client.get_food_details(fdc_id)

      # If the fetch fails, return nil. The NoteEmbeddingJob handles the failure.
      details_dto.nil? ? nil : details_dto.to_h
    end

    # --- DEBUGGING: Check what the cache returned ---
    if result.is_a?(Hash)
      Rails.logger.debug "Cache Result: Found Hash for FDC ID: #{fdc_id}"
    elsif result.nil?
      Rails.logger.warn "Cache Result: Returned nil for FDC ID: #{fdc_id}"
    else
      Rails.logger.error "Cache Result: Unexpected object of class #{result.class} for FDC ID: #{fdc_id}"
    end
    # -----------------------------------------------

    result
  end

  # Contract: Used by FoodsController to search for food items
  # Implements Solid Cache (P2) for search results.
  def execute_search(query)
    # Normalize the query for a consistent cache key
    normalized_query = query.to_s.strip.downcase.parameterize
    cache_key = "food_search_#{normalized_query}"

    # Caching (P2 - Solid Cache) is implemented here with a 48h TTL
    search_results = Rails.cache.fetch(cache_key, expires_in: 48.hours) do
      Rails.logger.info "Cache Miss: Executing USDA search for: '#{query}'"
      @client.search_foods(query) # Returns an Array of FoodSearchResult DTOs
    end

    # The controller will handle pagination (P6) with Pagy on this array.
    search_results
  rescue StandardError => e
    Rails.logger.error "Food search failed: #{e.message}"
    # Return empty array on failure to prevent a full application crash
    []
  end
end
