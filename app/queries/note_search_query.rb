class NoteSearchQuery
  # Blueprint specifies cosine distance threshold of 0.5 (P4)
  SIMILARITY_THRESHOLD = 0.5

  # Contract: execute_semantic_search (Phase 3.1)
  # Returns a struct with pagy and records
  #
  # Parameters:
  # - embedding: SemanticQueryVector (the vector representation of the user's search query)
  # - user: User (for authorization scope)
  # - params: Hash (containing pagination parameters like :page)
  def execute_semantic_search(query_embedding, user, params)
    query_vector = query_embedding.to_a

    # We must format the vector array as a string readable by PostgreSQL's `vector` type.
    # e.g., '[0.1, 0.2, 0.3, ...]'
    pg_vector_string = "[#{query_vector.join(',')}]"

    # 1. Base Scope (Authorization and Readiness)
    # Scope 1: User notes (Authorization)
    # Scope 2: Only notes that have successfully completed the embedding job (:completed)
    base_scope = user.notes.embedding_completed

    # 2. Vector Search (P4)
    # Uses the cosine distance operator (<=>) and applies the threshold.
    # Note: pgvector returns distance, where 0 is perfect similarity and 2 is maximum dissimilarity.
    # A threshold of 0.5 means a distance less than 0.5 is considered a good match.

    search_scope = base_scope.where(
      "embedding <=> ?::vector < ?",
      pg_vector_string,
      SIMILARITY_THRESHOLD
    )

    # 3. Order by Similarity
    # Order by the computed distance, so the most relevant results (closest to 0) appear first.
    results = search_scope.order(Arel.sql("embedding <=> '#{pg_vector_string}'"))

    # 4. Return results (controller will handle pagination)
    results
  end
end
