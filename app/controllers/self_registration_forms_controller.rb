class SelfRegistrationFormsController < ApplicationController
  allow_unauthenticated_access
  allow_jovenes
  self.public_form = true
  layout "auth"

  rate_limit to: 120, within: 10.minutes, only: :create, name: "link",
             by: -> { Digest::SHA256.hexdigest(params[:token].to_s) },
             with: -> { redirect_to self_registration_form_path(params[:token]), alert: "Son muchos registros seguidos: espera unos minutos y sigue." }
  rate_limit to: 30, within: 10.minutes, only: :create, name: "ip",
             with: -> { redirect_to self_registration_form_path(params[:token]), alert: "Son muchos registros seguidos: espera unos minutos y sigue." }

  before_action :set_link

  def show
    @participant = Participant.new(rol: @link.rol)
    @registration = SelfRegistration.new
  end

  def create
    @registration = SelfRegistration.from_form(@link, params.fetch(:participant, {}).permit(*SelfRegistration::FIELDS, :document_type))
    @registration.photo.attach(params.dig(:self_registration, :photo)) if params.dig(:self_registration, :photo).respond_to?(:content_type)
    @participant = @registration.to_participant
    if @registration.save
      redirect_to self_registration_form_done_path(@link.token, nombre: @participant.first_name)
    else
      @participant.assign_attributes(birth_date: params.dig(:participant, :birth_date)) if @participant.birth_date.nil?
      render :show, status: :unprocessable_entity
    end
  end

  def done
    @name = params[:nombre].to_s.first(40)
  end

  private
    def set_link
      @link = RegistrationLink.find_active(params[:token])
      render :unavailable, status: :not_found unless @link
    end
end
