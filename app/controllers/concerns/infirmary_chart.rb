module InfirmaryChart
  extend ActiveSupport::Concern

  private
    def load_infirmary_chart(participant)
      @participant = participant
      @visits = participant.infirmary_visits.includes(notes: { doses: :inventory_item })
                           .order(Arel.sql("coalesce(infirmary_visits.admitted_at, infirmary_visits.announced_at) DESC"))
      @ongoing = @visits.find { |visit| visit.discharged_at.nil? }
      @read_notes = can_read_infirmary_notes?(participant)
      @company = participant.company
      @notified = can_operate_infirmary? ? notified_people(@ongoing&.entry_alert) : []
      @medicines = can_operate_infirmary? ? InventoryItem.medicines.to_a : []
    end

    def notified_people(alert)
      return [] if alert.nil?

      Participant.where(id: alert.recipient_ids).includes(user: :push_subscriptions).order(:first_name, :last_name).to_a
    end
end
