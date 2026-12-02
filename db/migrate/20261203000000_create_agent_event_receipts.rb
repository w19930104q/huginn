class CreateAgentEventReceipts < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_event_receipts do |t|
      t.references :agent, null: false, foreign_key: true
      t.references :event, null: false, foreign_key: true
      t.timestamps
    end

    add_index :agent_event_receipts, [:agent_id, :event_id], unique: true,
      name: 'idx_agent_event_receipts_on_agent_and_event'
  end
end
