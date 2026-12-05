# La respuesta al mensaje del tema personal (shared/_theme_greeting): «¡Me encanta!» lo deja y, sin recargar,
# cierra el mensaje y hace caer unos pétalos (shared/_petals); «Prefiero los colores de siempre» lo quita y
# recarga la página con los colores de todos. En cualquier caso el mensaje no vuelve a salir.
class ThemesController < ApplicationController
  allow_jovenes

  def update
    user = Current.user
    keep = params[:keep] == "1"
    user.update!(theme_greeted_at: Time.current, theme: keep ? user.theme : nil)

    if keep
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: [ turbo_stream.remove("theme-greeting"), turbo_stream.append_all("body", partial: "shared/petals") ]
        end
        format.html { redirect_back_or_to dashboard_path }
      end
    else
      redirect_back_or_to dashboard_path, status: :see_other
    end
  end
end
