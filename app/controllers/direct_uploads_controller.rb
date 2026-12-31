class DirectUploadsController < ActiveStorage::DirectUploadsController
  include Authentication

  MAX_BYTES = 15.megabytes

  before_action -> { head :forbidden if Current.user&.hotel? }
  before_action :require_image

  private
    def require_image
      blob = params.require(:blob)
      return if blob[:content_type].to_s.start_with?("image/") && blob[:byte_size].to_i.between?(1, MAX_BYTES)
      return if manual_pdf?(blob) || event_video?(blob)

      render json: { error: "Solo se pueden subir imágenes de hasta #{MAX_BYTES / 1.megabyte} MB" }, status: :unprocessable_content
    end

    def event_video?(blob)
      Current.user&.content_manager? && Video::CONTENT_TYPES.include?(blob[:content_type]) && blob[:byte_size].to_i.between?(1, Video::MAX_BYTES)
    end

    def manual_pdf?(blob)
      Current.user&.content_manager? && blob[:content_type] == "application/pdf" && blob[:byte_size].to_i.between?(1, Manual::MAX_BYTES)
    end
end
