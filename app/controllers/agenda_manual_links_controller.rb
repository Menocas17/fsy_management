class AgendaManualLinksController < ApplicationController
  before_action :require_agenda_manager!

  def show
    @manuals = Manual.kinds.keys.reverse.map { |kind| Manual.for(kind) }.select(&:available?)
    @activities_by_day = Activity.chronological.group_by(&:day)
  end

  def update
    changed = save_pages
    if changed.positive?
      record_audit!(category: :agenda, action: "updated", target: nil,
                    summary: "Enlazó #{helpers.pluralize(changed, "actividad", plural: "actividades")} de la agenda con los manuales")
    end
    redirect_to agenda_manual_links_path, notice: changed.positive? ? "Enlaces guardados." : "No hubo cambios que guardar."
  end

  private
    def save_pages
      ids = params.fetch(:pages, {}).keys
      pages = params.permit(pages: ids.index_with { Manual.kinds.keys }).fetch(:pages, {}).to_h
      Activity.transaction do
        Activity.where(id: ids).to_a.count do |activity|
          activity.assign_attributes(submitted_pages(pages[activity.id]))
          # Sin las demás validaciones: una actividad vieja fuera de los días del evento no debe tumbar el lote.
          activity.changed? && activity.save!(validate: false)
        end
      end
    end

    def submitted_pages(values)
      values.slice(*Manual.kinds.keys).filter_map { |kind, value|
        number = Integer(value, 10, exception: false)
        next if value.present? && !number&.between?(1, Manual::MAX_PAGE)

        [ Activity::MANUAL_PAGE_COLUMNS.fetch(kind), number ]
      }.to_h
    end
end
