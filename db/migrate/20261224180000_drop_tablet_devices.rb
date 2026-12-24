class DropTabletDevices < ActiveRecord::Migration[7.1]
  def up
    drop_table :tablet_devices
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
