class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  include Pagy::Method

  def current_user
    @current_user ||= User.first || User.create!(email: "dev@example.com", password: "password")
  end
  helper_method :current_user

  def authenticate_user!
    redirect_to root_path, alert: "Please log in." unless current_user
  end
end
