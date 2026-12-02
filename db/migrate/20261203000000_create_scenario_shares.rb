class CreateScenarioShares < ActiveRecord::Migration[6.1]
  def change
    create_table :scenario_shares do |t|
      t.references :scenario, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :role, null: false, default: 'viewer'

      t.timestamps
    end

    add_index :scenario_shares, [:scenario_id, :user_id], unique: true
  end
end
