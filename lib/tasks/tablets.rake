# Usage: rails "tablets:issue_keys[0309,0310:2]" where 0310:2 is the second tablet of station 0310.
# Issuing a key again replaces the previous one. Keys are shown only here.
namespace :tablets do
  desc 'Create the tablet inbox, its local bot and custom attributes'
  task setup: :environment do
    tablets = Tablets::SetupService.run
    puts "inbox #{tablets.inbox_id}\tlocal bot #{tablets.local_bot_id}\t#{tablets.ready? ? 'ready' : 'main bot is not active'}"
  end

  desc 'Issue or replace tablet API keys'
  task issue_keys: :environment do |_task, args|
    abort 'Pass stations: rails "tablets:issue_keys[0309,0310:2]"' if args.extras.empty?

    args.extras.each do |tablet|
      station, panel = tablet.strip.split(':', 2)
      panel ||= '1'
      puts [station, panel, TabletDevice.issue_key(station, panel)].join("\t")
    end
  end

  desc 'Revoke tablet API keys'
  task revoke_keys: :environment do |_task, args|
    args.extras.each do |tablet|
      station, panel = tablet.strip.split(':', 2)
      panel ||= '1'
      TabletDevice.find_by!(station_number: station, panel: panel).destroy!
      puts "#{station}\t#{panel}\trevoked"
    end
  end
end
