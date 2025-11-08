SemanticQueryVector = Data.define(:vector_array) do
  # Add validation to ensure it's a 768-element array of floats if necessary,
  # but for initial implementation, just defining the structure is sufficient.
  def to_a
    vector_array
  end
end
