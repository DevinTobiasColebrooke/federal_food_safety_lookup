Rails.application.routes.draw do
  # Standard setup (assuming Rails default setup for sessions/users/etc.)
  # NOTE: Devise or a custom authentication solution (like the requested has_secure_password)
  # would define these routes, but we stub them for now:
  # resources :users, only: [:new, :create]
  # resource :session, only: [:new, :create, :destroy]

  # Root page
  root "foods#index"

  # Foods Controller (Workflow A)
  # The search results will typically be fetched via GET request parameters
  get "search", to: "foods#search", as: :food_search
  resources :foods, only: [ :show ] do
    # Nested notes for a specific food item
    resources :notes, only: [ :index, :create ], module: :foods
  end

  # Notes Controller (Workflow C - Semantic Search)
  resources :notes, only: [ :index, :show ] do
    collection do
      # Dedicated route for semantic similarity search
      get "semantic", to: "notes#semantic_search", as: :semantic_search
    end
  end
end
