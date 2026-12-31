class VideoTutorialsController < ApplicationController
  allow_jovenes only: %i[index show]
  allow_hotel only: %i[index show]
  before_action :require_tutorials_manager!, except: %i[index show]
  before_action :set_tutorial, only: %i[edit update destroy]

  def index
    @can_switch = Current.user.full_access? && Current.user.participant.present?
    @everything = Current.user.full_access? && (!@can_switch || params[:ver] == "todos")
    tutorials = @everything ? VideoTutorial.all : VideoTutorial.for_user(Current.user)
    @tutorials_by_category = tutorials.in_order.with_attached_poster.group_by(&:category)
  end

  def show
    @tutorial = VideoTutorial.visible_to(Current.user).find_by(id: params[:id])
    redirect_to video_tutorials_path, alert: "Ese tutorial no está disponible para ti." unless @tutorial
    return unless @tutorial && @tutorial.install_platform.nil? && !Current.viewing_as?

    Current.user.update_columns(video_tutorial_seen_at: Time.current) if Current.user.video_tutorial_seen_at.nil?
  end

  def new
    @tutorial = VideoTutorial.new(roles: Participant::ROLE_LABELS.keys - [ "joven" ])
  end

  def create
    @tutorial = VideoTutorial.new(tutorial_params)
    @tutorial.uploaded_by_name = Current.real_user&.participant&.full_name || "Administrador del sistema"

    if @tutorial.save
      record_audit!(category: :tutoriales, action: "created", target: nil, summary: "Subió el tutorial «#{@tutorial.title}»")
      redirect_to video_tutorial_path(@tutorial), notice: "Tutorial subido."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    attributes = tutorial_params
    attributes = attributes.except(:file, :poster, :duration_seconds) if attributes[:file].blank?

    if @tutorial.update(attributes)
      record_audit!(category: :tutoriales, action: "updated", target: nil, summary: "Editó el tutorial «#{@tutorial.title}»")
      redirect_to video_tutorial_path(@tutorial), notice: "Tutorial actualizado."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @tutorial.destroy
    record_audit!(category: :tutoriales, action: "destroyed", target: nil, summary: "Quitó el tutorial «#{@tutorial.title}»")
    redirect_to video_tutorials_path, status: :see_other, notice: "Tutorial quitado."
  end

  private
    def set_tutorial
      @tutorial = VideoTutorial.find(params[:id])
    end

    def tutorial_params
      params.expect(video_tutorial: [ :title, :description, :category, :permission, :install_platform, :file, :poster, :duration_seconds, roles: [] ])
    end

    def require_tutorials_manager!
      redirect_to video_tutorials_path, alert: "Solo el acceso total sube los tutoriales." unless Current.user.full_access?
    end
end
