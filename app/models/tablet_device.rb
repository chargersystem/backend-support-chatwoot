# == Schema Information
#
# Table name: tablet_devices
#
#  id             :bigint           not null, primary key
#  key_digest     :string           not null
#  panel          :string           default("1"), not null
#  station_number :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#
# Indexes
#
#  index_tablet_devices_on_key_digest                (key_digest) UNIQUE
#  index_tablet_devices_on_station_number_and_panel  (station_number,panel) UNIQUE
#
class TabletDevice < ApplicationRecord
  KEY_PREFIX = 'tab_'.freeze
  IDENTIFIER = /\A[A-Za-z0-9_-]{1,40}\z/

  validates :station_number, :panel, format: { with: IDENTIFIER }

  # Only the digest is stored, so a key is readable once: when it is issued.
  def self.issue_key(station_number, panel = '1')
    key = "#{KEY_PREFIX}#{SecureRandom.urlsafe_base64(32)}"
    find_or_initialize_by(station_number: station_number, panel: panel).update!(key_digest: digest(key))
    key
  end

  def self.authenticate(key)
    find_by(key_digest: digest(key)) if key.is_a?(String) && key.start_with?(KEY_PREFIX)
  end

  def self.digest(key)
    Digest::SHA256.hexdigest(key)
  end

  def conversation_identifier
    "tablet_device:#{id}"
  end
end
