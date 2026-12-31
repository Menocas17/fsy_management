class ManualsController < ApplicationController
  allow_jovenes only: %i[show read]
  before_action :set_manual, only: %i[read upload remove]
  before_action :require_manual_uploader!, only: %i[upload remove]
  before_action :require_superadmin_for_links!, only: %i[links update_links]

  def show
    @manuals = Manual.kinds_for(Current.user).map { |kind| Manual.for(kind) }
    @links = ManualLinks.all
  end

  def read
    unless Manual.kinds_for(Current.user).include?(@manual.kind)
      return redirect_to(manuals_path, alert: "Ese manual es para el staff.")
    end
    return redirect_to(manuals_path, alert: "#{@manual.title} todavía no está disponible.") unless @manual.available?

    allow_offline_copy if request.headers["X-Fsy-Warm"].present?
  end

  def upload
    file = params[:file]
    return redirect_to(manuals_path, alert: "Elige el PDF del #{@manual.title.downcase}.") if file.blank?

    replacing = @manual.available?
    @manual.file.attach(file)
    @manual.uploaded_by_name = Current.real_user&.participant&.full_name || "Administrador del sistema"
    if @manual.save
      record_audit!(category: :manuales, action: "updated", target: nil,
                    summary: "#{replacing ? "Reemplazó" : "Subió"} el PDF del #{@manual.title.downcase}")
      check_links = " Revisa los enlaces de la agenda: las páginas pueden haber cambiado." if replacing && Activity.linked_to_manual?(@manual.kind)
      redirect_to manuals_path, notice: "#{@manual.title} #{replacing ? "reemplazado" : "subido"}.#{check_links}"
    else
      redirect_to manuals_path, alert: "#{@manual.title}: #{@manual.errors.full_messages.to_sentence}."
    end
  end

  def remove
    return redirect_to(manuals_path) unless @manual.persisted? && @manual.available?

    @manual.file.purge_later
    record_audit!(category: :manuales, action: "destroyed", target: nil, summary: "Quitó el PDF del #{@manual.title.downcase}")
    redirect_to manuals_path, status: :see_other, notice: "#{@manual.title} quitado."
  end

  def links
    @links = ManualLinks::LINKS.map { |key, link| link.merge(key: key, url: ManualLinks.url(key)) }
  end

  def update_links
    invalid = ManualLinks.update(params.fetch(:links, {}).permit(*ManualLinks::LINKS.keys).to_h)
    if invalid.any?
      titles = invalid.map { |key| ManualLinks::LINKS[key][:title] }
      return redirect_to(links_manuals_path, alert: "Revisa #{titles.to_sentence(last_word_connector: " y ")}: tiene que ser una dirección completa (https://…).")
    end

    record_audit!(category: :manuales, action: "updated", target: nil, summary: "Actualizó los enlaces a la Biblioteca del Evangelio")
    redirect_to manuals_path, notice: "Enlaces guardados."
  end

  private
    def set_manual
      @manual = Manual.for(params[:kind])
    end

    def require_manual_uploader!
      redirect_to manuals_path, alert: "Solo el acceso total sube los manuales." unless Current.user.content_manager?
    end

    def require_superadmin_for_links!
      redirect_to manuals_path, alert: "Solo el administrador cambia los enlaces." unless Current.user.superadmin?
    end
end
