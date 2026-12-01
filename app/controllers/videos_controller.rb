# Videos del FSY (Video): todos ven los de todos, el staff también los suyos. Subir, editar y quitar es del acceso
# total, como los manuales. El archivo y la portada ya llegan subidos a R2 (video_upload_controller.js): el
# formulario solo trae sus referencias firmadas, porque un video de cientos de MB no puede pasar por Rails.
class VideosController < ApplicationController
  allow_jovenes only: %i[index show]
  before_action :require_video_manager!, except: %i[index show]
  before_action :set_video, only: %i[show edit update destroy]

  def index
    @videos = Video.visible_to(Current.user).recent.with_attached_poster
  end

  def show
    redirect_to videos_path, alert: "Ese video es para el staff." unless Video.visible_to(Current.user).exists?(@video.id)
  end

  def new
    @video = Video.new
  end

  def create
    @video = Video.new(video_params)
    @video.uploaded_by_name = uploader_name

    if @video.save
      record_audit!(category: :videos, action: "created", target: nil, summary: "Subió el video «#{@video.title}»")
      redirect_to video_path(@video), notice: "Video subido."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    attributes = video_params
    # Sin video nuevo, se queda el de antes (y su portada).
    attributes = attributes.except(:file, :poster, :duration_seconds) if attributes[:file].blank?

    if @video.update(attributes)
      record_audit!(category: :videos, action: "updated", target: nil, summary: "Editó el video «#{@video.title}»")
      redirect_to video_path(@video), notice: "Video actualizado."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @video.destroy
    record_audit!(category: :videos, action: "destroyed", target: nil, summary: "Quitó el video «#{@video.title}»")
    redirect_to videos_path, status: :see_other, notice: "Video quitado."
  end

  private
    def set_video
      @video = Video.find(params[:id])
    end

    def video_params
      params.expect(video: [ :title, :description, :audience, :file, :poster, :duration_seconds ])
    end

    def uploader_name
      Current.real_user&.participant&.full_name || "Administrador del sistema"
    end

    def require_video_manager!
      redirect_to videos_path, alert: "Solo el acceso total sube los videos." unless Current.user.full_access?
    end
end
