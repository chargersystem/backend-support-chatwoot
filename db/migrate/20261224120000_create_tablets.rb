class CreateTablets < ActiveRecord::Migration[7.1]
  def change
    create_table :tablet_devices do |t|
      t.string :station_number, null: false
      t.string :panel, null: false, default: '1'
      t.string :key_digest, null: false, index: { unique: true }
      t.timestamps
      t.index [:station_number, :panel], unique: true
    end

    create_table :tablet_inboxes do |t|
      t.references :inbox, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.references :local_bot, null: false, foreign_key: { to_table: :agent_bots }
      t.timestamps
    end
  end
end
