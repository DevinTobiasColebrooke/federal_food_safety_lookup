class AddAiSUmmaryToNotes < ActiveRecord::Migration[8.0]
  def change
    add_column :notes, :ai_summary, :text
  end
end
