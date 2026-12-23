module ViewAsReadOnly
  extend ActiveSupport::Concern

  included do
    before_action :block_writes_while_viewing_as
  end

  private
    def block_writes_while_viewing_as
      return unless Current.viewing_as?
      return if request.get? || request.head?

      message = "Viendo como otra persona solo se mira: sal de «Ver como» para hacer cambios."
      respond_to do |format|
        format.html { redirect_back_or_to dashboard_path, alert: message }
        format.any { render json: { error: message }, status: :forbidden }
      end
    end
end
