# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AutoAssignmentHandler do
  describe 'assignment v2 trigger' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account, enable_auto_assignment: true) }
    let(:agent_bot) { create(:agent_bot, account: account) }
    let!(:conversation) { create(:conversation, account: account, inbox: inbox, status: 'pending', ai_assignee: agent_bot) }

    before do
      account.enable_features!('assignment_v2')
      allow(AutoAssignment::AssignmentJob).to receive(:enqueue_for_inbox)
    end

    it 'enqueues the assignment job only after the bot handoff commits' do
      Conversation.transaction do
        conversation.bot_handoff!

        expect(AutoAssignment::AssignmentJob).not_to have_received(:enqueue_for_inbox)
      end

      expect(AutoAssignment::AssignmentJob).to have_received(:enqueue_for_inbox).with(inbox.id).once
    end

    it 'does not enqueue the assignment job when the save rolls back' do
      Conversation.transaction do
        conversation.bot_handoff!
        raise ActiveRecord::Rollback
      end

      expect(AutoAssignment::AssignmentJob).not_to have_received(:enqueue_for_inbox)
    end

    it 'assigns the handed-off conversation when the job runs' do
      agent = create(:user, account: account, auto_offline: false)
      create(:inbox_member, inbox: inbox, user: agent)
      allow(AutoAssignment::AssignmentJob).to receive(:enqueue_for_inbox).and_call_original

      perform_enqueued_jobs { conversation.bot_handoff! }

      expect(conversation.reload.assignee).to eq(agent)
    end
  end
end
