FoodDetailData = Data.define(:fdc_id, :description, :nutrients, :ingredients) do
  # Helper to easily convert to the hash structure expected by the summary service
  def to_h
    super.transform_keys(&:to_s)
  end
end
