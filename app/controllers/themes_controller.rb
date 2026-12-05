# La respuesta al mensaje del tema personal (shared/_theme_greeting): «¡Me encanta!» lo deja, «Prefiero los
# colores de siempre» lo quita. En cualquier caso el mensaje no vuelve a salir.
class ThemesController < ApplicationController
  allow_jovenes

  def update
    user = Current.user
    user.update!(theme_greeted_at: Time.current, theme: params[:keep] == "1" ? user.theme : nil)
    redirect_back_or_to dashboard_path
  end
end
