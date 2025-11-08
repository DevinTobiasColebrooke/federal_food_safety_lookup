class CreateNotes < ActiveRecord::Migration[8.0]
  def change
    create_table :notes do |t|
      t.string :title
      t.text :content
      t.integer :food_fdc_id
      t.integer :embedding_status, default: 0, null: false # Enum: 0=pending, 1=completed, 2=failed
      t.references :user, null: false, foreign_key: true

      # *** CRITICAL: Custom vector type added manually ***
      t.vector :embedding, limit: 768

      t.timestamps
    end

    # B-tree indexes for relational queries
    add_index :notes, :food_fdc_id

    # P4.2: High-Performance HNSW index for vector similarity search
    add_index :notes, :embedding, using: :hnsw, opclass: :vector_l2_ops
  end
end
