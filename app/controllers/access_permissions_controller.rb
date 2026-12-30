class AccessPermissionsController < ApplicationController
  before_action :require_superadmin!
  before_action :set_user, only: %i[show update]

  def index
    scope = User.grantable.merge(Participant.search_full_name(params[:query])).merge(Participant.by_role(params[:rol]))
    scope = scope.with_grant(params[:acceso]) if AccessCatalog::KEYS.include?(params[:acceso])
    @filtered = %i[query rol acceso].any? { |key| params[key].present? }
    @granted_count = User.grantable.with_any_grant.count
    @pagy, @users = pagy(scope.includes(participant: [ :logistics_area, Participant::AVATAR_PRELOAD ])
                              .order(Arel.sql("cardinality(users.access_grants) = 0"), "participants.first_name", "participants.last_name", :id), limit: 30)
  end

  def show
    @states = AccessCatalog.states_for(@user)
  end

  def update
    before = @user.access_grants
    by_role = AccessCatalog.states_for(@user).filter_map { |item, (state)| item.key if state == :role }
    @user.update!(access_grants: Array(params[:accesos]).map(&:to_s) - by_role)
    given = AccessCatalog.names(@user.access_grants - before)
    taken = AccessCatalog.names(before - @user.access_grants)
    return redirect_to(access_permission_path(@user), notice: "No cambiaste ningún acceso.") if given.empty? && taken.empty?

    changes = [ ("le dio #{quoted(given)}" if given.any?), ("le quitó #{quoted(taken)}" if taken.any?) ].compact.join(" y ")
    record_audit!(category: :cuentas, action: "updated", target: @user.participant,
                  summary: "Cambió los accesos de #{@user.participant.full_name}: #{changes}")
    redirect_to access_permission_path(@user), notice: "Accesos de #{@user.participant.full_name} guardados. Ya los tiene."
  end

  def roles
    @areas = LogisticsArea::FLAGS.keys.index_with { |flag| LogisticsArea.where(flag => true).alphabetical.pluck(:name) }
  end

  private
    def set_user
      @user = User.grantable.includes(participant: :logistics_area).find(params[:id])
    end

    def quoted(names)
      spanish_list(names.map { |name| "«#{name}»" })
    end

    def require_superadmin!
      redirect_to dashboard_path, alert: "Solo el administrador del sistema maneja los accesos." unless Current.user&.superadmin?
    end
end
