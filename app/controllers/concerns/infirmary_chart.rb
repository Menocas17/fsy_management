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
      @medicines = can_operate_infirmary? ? InventoryItem.medicines.to_a : []
    end
end
