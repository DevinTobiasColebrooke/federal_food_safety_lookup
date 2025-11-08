class FoodsController < ApplicationController
  before_action :authenticate_user!

  def index
    # Renders the main search page where the search form resides
  end

  # Handles Workflow A: Instant Food Search (Pagy P6, Caching P2)
  def search
    query = params[:query]

    if query.present?
      begin
        service = UsdaFoodSearchService.new

        # 1. Execute search (uses Solid Cache, P2)
        results = service.execute_search(query)

        Rails.logger.info "Controller: Got #{results.length} results from service"
        Rails.logger.info "Controller: First result class: #{results.first.class}" if results.any?

        # 2. Apply Pagy pagination (P6) - Using :offset paginator for array collections
        @pagy, @search_results = pagy(:offset, results, limit: 10)

        Rails.logger.info "Controller: Pagy count: #{@pagy.count}, items: #{@search_results.length}"

        # We render to the specific Turbo Frame ID (Phase 6.2)
        render turbo_stream: turbo_stream.update(
          "food_search_results",
          partial: "foods/search_results",
          locals: { search_results: @search_results, pagy: @pagy }
        )
      rescue => e
        Rails.logger.error "Search error: #{e.class} - #{e.message}"
        Rails.logger.error e.backtrace.first(10).join("\n")
        render turbo_stream: turbo_stream.update(
          "food_search_results",
          "<div class='p-4 text-red-500'>Search failed: #{e.message}</div>"
        )
      end
    else
      # If no query, clear the results frame
      render turbo_stream: turbo_stream.update("food_search_results", "")
    end
  end

  def show
    @fdc_id = params[:id].to_i
    service = UsdaFoodSearchService.new

    # Fetch details (uses Solid Cache, P2)
    @food_detail = service.fetch_details(@fdc_id)

    # Notes associated with this food (scoped to the current user)
    @notes = current_user.notes.where(food_fdc_id: @fdc_id).order(created_at: :desc)

    if @food_detail.nil?
      redirect_to root_path, alert: "Food details not found."
    end
  end
end
