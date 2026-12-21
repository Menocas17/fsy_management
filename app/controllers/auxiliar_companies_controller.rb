class AuxiliarCompaniesController < ApplicationController
  before_action :set_auxiliar_company, only: %i[show edit update destroy assign_staff remove_staff]
  before_action :require_company_revealed!
  before_action :require_full_company_access!, only: %i[new create destroy]
  before_action :require_company_edit!, only: %i[edit update assign_staff remove_staff]
  before_action :require_company_staffing!, only: %i[assign_staff remove_staff]

  FIELD_LABELS = { "name" => "nombre" }.freeze

  def index
    @auxiliar_companies = AuxiliarCompany.in_company_order(AuxiliarCompany.includes(:assistant_counselors, auxiliars: Participant::AVATAR_PRELOAD, companies: :counselors))
    @jovenes_counts = Participant.joven.joins(:company).where.not(companies: { auxiliar_company_id: nil })
                                 .group("companies.auxiliar_company_id").count
  end

  def show
    load_auxiliars
    @companies = @auxiliar_company.companies.by_number.includes(:auxiliar_company, counselors: Participant::AVATAR_PRELOAD)
    @jovenes_counts = Company.jovenes_counts
    @room_counts = Company.room_counts
  end

  def new
    @auxiliar_company = AuxiliarCompany.new
  end

  def create
    @auxiliar_company = AuxiliarCompany.new(auxiliar_company_params)
    if @auxiliar_company.save
      record_audit!(category: :companias, action: "created", target: @auxiliar_company,
                    summary: "Creó la compañía auxiliar #{@auxiliar_company.name}")
      redirect_to @auxiliar_company, notice: "Compañía auxiliar creada exitosamente."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    load_staff_options
  end

  def update
    if @auxiliar_company.update(auxiliar_company_params)
      fields = changed_field_labels(@auxiliar_company, FIELD_LABELS)
      if fields.any?
        record_audit!(category: :companias, action: "updated", target: @auxiliar_company,
                      summary: "Actualizó #{spanish_list(fields)} de la compañía auxiliar #{@auxiliar_company.name}")
      end
      redirect_to @auxiliar_company, notice: "Compañía auxiliar actualizada exitosamente."
    else
      load_staff_options
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    unless @auxiliar_company.destroy
      return redirect_to auxiliar_company_path(@auxiliar_company),
                         alert: "No se pudo eliminar: #{@auxiliar_company.errors.full_messages.to_sentence.presence || "inténtalo de nuevo"}."
    end

    record_audit!(category: :companias, action: "destroyed", target: @auxiliar_company,
                  summary: "Eliminó la compañía auxiliar #{@auxiliar_company.name}")
    redirect_to auxiliar_companies_path, status: :see_other, notice: "Compañía auxiliar eliminada."
  end

  def assign_staff
    # Solo uno de los que ofrece la página (load_staff_options): auxiliar o consejero asistente, del género que le
    # falta a ese rol y sin otra rama.
    load_staff_options
    candidate = @auxiliar_candidates.find_by(id: membership_params[:participant_id]) ||
                @assistant_candidates.find_by(id: membership_params[:participant_id])
    return redirect_to edit_auxiliar_company_path(@auxiliar_company, anchor: "lideres"), alert: "Esa persona no se puede asignar a esta compañía auxiliar." unless candidate

    @membership = @auxiliar_company.memberships.build(participant: candidate)
    if save_membership(@membership)
      record_audit!(category: :companias, action: "assigned_staff", target: @auxiliar_company,
                    summary: "Asignó a #{@membership.participant.full_name} en la compañía auxiliar #{@auxiliar_company.name}")
      redirect_to edit_auxiliar_company_path(@auxiliar_company, anchor: "lideres"), notice: "Personal asignado."
    else
      redirect_to edit_auxiliar_company_path(@auxiliar_company, anchor: "lideres"), alert: @membership.errors.full_messages.to_sentence
    end
  end

  def remove_staff
    membership = @auxiliar_company.memberships.includes(:participant).find(params[:membership_id])
    unless membership.destroy
      return redirect_to edit_auxiliar_company_path(@auxiliar_company, anchor: "lideres"), alert: "No se pudo quitar a #{membership.participant.full_name}."
    end

    record_audit!(category: :companias, action: "removed_staff", target: @auxiliar_company,
                  summary: "Removió a #{membership.participant.full_name} de la compañía auxiliar #{@auxiliar_company.name}")
    redirect_to edit_auxiliar_company_path(@auxiliar_company, anchor: "lideres"), notice: "Personal removido."
  end

  private
    # Dos pestañas asignando el mismo lugar a la vez: la validación pasa en las dos y la base frena a la segunda.
    def save_membership(membership)
      membership.save
    rescue ActiveRecord::RecordNotUnique
      membership.errors.add(:base, "Ese lugar se acaba de ocupar. Recarga la página.")
      false
    end

    def set_auxiliar_company
      @auxiliar_company = AuxiliarCompany.from_param(params[:id])
      redirect_to_canonical(@auxiliar_company)
    end

    def load_auxiliars
      @auxiliars = @auxiliar_company.auxiliars.with_attached_avatar.order(gender: :desc)
      @assistants = @auxiliar_company.assistant_counselors.with_attached_avatar.order(gender: :desc)
    end

    # Auxiliares and consejeros asistentes are the auxiliary company's own staff (1 man, 1 woman each); counselors
    # are managed per company.
    def load_staff_options
      load_auxiliars
      @companies = @auxiliar_company.companies.by_number.includes(:counselors)
      @auxiliar_membership_ids = @auxiliar_company.memberships.where(role: Membership::BRANCH_ROLES).pluck(:participant_id, :id).to_h
      @auxiliar_candidates = branch_candidates(:auxiliar, @auxiliars)
      @assistant_candidates = branch_candidates(:consejero_asistente, @assistants)
    end

    # Los de ese rol del género que le falta a la rama y que no están en otra.
    def branch_candidates(rol, seated)
      Participant.where(rol: rol, gender: %w[H M] - seated.map(&:gender))
                 .where.not(id: Membership.where(associable_type: "AuxiliarCompany", role: rol).select(:participant_id))
                 .order(:first_name, :last_name)
    end

    # Solo el nombre: los coordinadores son los mismos para todas las ramas (los del rol coordinador).
    def auxiliar_company_params
      params.expect(auxiliar_company: [ :name ])
    end

    def membership_params
      params.permit(:participant_id)
    end
end
