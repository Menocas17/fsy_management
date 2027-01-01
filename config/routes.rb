Rails.application.routes.draw do
  # En el VPS el proxy atiende también el www y la dirección vieja de sslip.io (config/deploy.yml): todo eso se
  # manda a APP_HOST para que la sesión y la app instalada vivan en un solo dominio. /up queda afuera porque el
  # proxy revisa la salud del contenedor con otro host.
  if Rails.env.production? && (canonical_host = ENV["APP_HOST"].presence)
    constraints(->(request) { request.host != canonical_host && request.path != "/up" }) do
      match "(*path)", via: :all, to: redirect(status: 301) { |_params, request| "https://#{canonical_host}#{request.fullpath}" }
    end
  end

  mount RailsIcons::Engine, at: "/rails_icons"
  resource :session
  resources :passwords, param: :token
  # Cambiar la contraseña ya adentro, con la actual: no depende del correo.
  resource :password_change, only: %i[edit update], path: "contrasena", path_names: { edit: "cambiar" }
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # La subida directa de Active Storage, pero con sesión y solo imágenes (DirectUploadsController). Va antes que
  # la ruta de fábrica, que queda tapada.
  post "rails/active_storage/direct_uploads" => "direct_uploads#create", as: :direct_uploads

  # PWA: el manifest permite instalar la app y el service worker recibe las notificaciones push.
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  # Sin conexión: la página que muestra el service worker cuando no hay red, y las páginas que guarda cada teléfono.
  get "sin-conexion" => "offline#show", as: :offline
  get "pantalla/:token" => "tv_screens#show", as: :tv_screen
  get "sin-conexion/paginas" => "offline#pages", as: :offline_pages

  # Defines the root path route ("/")
  # root "posts#index"
  root "sessions#new"
  resource :dashboard, only: [ :show ]
  resource :organigrama, only: [ :show ], controller: "organigrama"
  resources :audit_logs, only: [ :index ], path: "historial"
  # Quién está en línea, sus sesiones abiertas y los intentos de entrar: solo para el superadmin.
  resources :accesses, only: [ :index ], path: "accesos"
  get "accesos/visitas" => "page_visits#index", as: :page_visits
  post "accesos/visitas" => "page_visits#create"
  # «Ver como» otra persona (su menú y sus permisos): solo el superadmin.
  resource :view_as, only: %i[create destroy], controller: "view_as", path: "ver-como"
  delete "accesos/sesiones/:id" => "accesses#destroy_session", as: :access_session
  get "accesos/roles" => "access_permissions#roles", as: :access_roles
  resources :access_permissions, only: %i[index show update], path: "accesos/permisos"
  # Finanzas: el panel y su configuración, las categorías y los gastos con sus tres etapas (docs/finanzas.md).
  resource :finances, only: %i[show edit update], path: "finanzas", path_names: { edit: "configurar" }
  resources :expense_categories, only: %i[new create edit update destroy], path: "finanzas/categorias",
                                 path_names: { new: "nueva", edit: "editar" }
  resources :expenses, path: "finanzas/gastos", path_names: { new: "presentar", edit: "editar" } do
    member do
      patch :approve, path: "aprobar"
      patch :reject, path: "rechazar"
      patch :withdraw, path: "retirar"
      patch :consolidate, path: "consolidar"
      patch :justify, path: "justificar"
      patch :approve_justification, path: "aprobar-justificacion"
      patch :reject_justification, path: "rechazar-justificacion"
    end
  end
  # El resumen de capacitaciones vive dentro de la agenda, que es donde se buscan las fechas.
  scope path: "agenda", as: :agenda do
    resources :trainings, path: "capacitaciones", path_names: { new: "nueva", edit: "editar" } do
      resources :attendances, only: %i[create destroy], controller: "training_attendances", path: "asistencia"
    end
  end

  # Lector general del panel: un gafete abre la ficha de la persona; un artículo, su ficha de inventario.
  # La búsqueda de toda la app (botón central de la barra inferior del modo simple).
  get "buscar" => "searches#show", as: :search
  # Preparación del evento: el detalle de lo que falta (en el inicio va el resumen).
  get "preparacion" => "event_readiness#show", as: :event_readiness
  # Lo que muestra la barra de búsqueda del escritorio mientras se escribe: jóvenes y staff.
  get "buscar/sugerencias" => "searches#suggestions", as: :search_suggestions
  # El tutorial: empezarlo (manda la alerta de práctica y devuelve los pasos) y terminarlo o saltarlo.
  resource :tutorial, only: %i[create update], path: "tutorial"
  get "escanear" => "scans#show", as: :scan
  get "escanear/buscar" => "scans#lookup", as: :scan_lookup

  # Registro de llegadas: la pantalla de escaneo, el padrón que se guarda en el dispositivo y la sincronización.
  get "registro" => "checkins#index", as: :checkins
  get "registro/padron" => "checkins#roster", as: :checkins_roster
  get "registro/registrados" => "checkins#registered", as: :registered_checkins
  post "registro" => "checkins#create", as: :register_checkins
  patch "registro/finalizar" => "checkins#finish", as: :finish_checkins
  delete "registro/finalizar" => "checkins#reopen"
  # Áreas de logística: sus banderas (Registro, Finanzas, Alimentación) y sus miembros.
  resources :logistics_areas, path: "areas", path_names: { new: "nueva", edit: "editar" } do
    resources :members, only: %i[create destroy], controller: "logistics_area_members", path: "miembros"
  end

  get "comidas" => "meals#index", as: :meals
  get "comidas/reporte" => "meals#report", as: :meals_report, constraints: { format: /pdf|xlsx/ }
  get "comidas/dietas" => "meals#diets", as: :meal_diets
  get "comidas/dietas/:participant_id" => "meal_diets#edit", as: :meal_diet
  patch "comidas/dietas/:participant_id" => "meal_diets#update"
  scope "comidas/:activity_id" do
    get "/" => "meals#show", as: :meal
    patch "/" => "meals#plan"
    patch "entregados" => "meals#serve", as: :meal_served
    patch "cierre" => "meals#close", as: :meal_closing
    patch "repeticiones" => "meals#repeats", as: :meal_repeats
    get "escaner" => "meal_scans#show", as: :meal_scanner
    post "escaner" => "meal_scans#create"
    get "padron" => "meal_scans#roster", as: :meal_roster
    get "avance" => "meal_scans#progress", as: :meal_progress
  end
  resources :inventories, only: %i[index show new create edit update destroy], path: "inventario" do
    collection do
      get :scan, path: "escanear"
    end
    resources :items, only: %i[new create], controller: "inventory_items", path: "articulos"
  end
  # El código del artículo es su identificador en la URL, así el QR lleva directo a su ficha.
  resources :inventory_items, only: %i[show edit update], path: "articulos" do
    collection do
      get :lookup, path: "buscar"
    end
    resources :movements, only: [ :create ], controller: "inventory_movements", path: "movimientos"
  end
  resources :reports, only: [ :index ], path: "reportes" do
    collection do
      get :participants, path: "participantes"
      get :rooms, path: "cuartos"
      get :rooms_workbook, path: "cuartos-excel"
      get :agenda
      get :badges, path: "gafetes"
      get :birthdays, path: "cumpleaneros"
      get :bishops, path: "obispos"
      get :inventory, path: "inventario"
      get :labels, path: "etiquetas"
      get :trainings, path: "capacitaciones"
      get :expenses, path: "gastos"
      get :expenses_workbook, path: "gastos-excel"
    end
  end
  # Carga masiva: subir el archivo y, de cada carga, su informe con las filas que esperan resolverse a mano.
  # Las compañías se suben aparte: solo compañías no dejan informe (cada fila entra o dice por qué no); con
  # sus jóvenes, sí (CompanyRosterImporter).
  post "carga-de-participantes/companias", to: "company_imports#create", as: :company_imports
  resources :participant_imports, only: %i[new create show], path: "carga-de-participantes", path_names: { new: "subir" } do
    resources :rows, only: %i[edit update], controller: "participant_import_rows", path: "filas", path_names: { edit: "corregir" } do
      member do
        patch :approve, path: "aprobar"
        patch :assign, path: "asignar"
        patch :discard, path: "descartar"
      end
    end
  end
  get "formulario/:token", to: "bishop_forms#show", as: :bishop_form
  post "formulario/:token", to: "bishop_forms#create"
  get "formulario/:token/avance", to: "bishop_forms#progress", as: :bishop_form_progress
  patch "formulario/:token/asistencia", to: "bishop_forms#attendance", as: :bishop_form_attendance
  get "formulario/:token/estado", to: "bishop_forms#status", as: :bishop_form_status
  resources :bishop_links, only: %i[index create update], path: "documentos-obispos/enlaces" do
    patch :revoke, on: :member, path: "revocar"
  end
  resources :document_trackings, only: %i[index show], path: "documentos-obispos/avance", param: :stake
  resources :stake_followers, only: %i[create destroy], path: "documentos-obispos/avance/seguimiento"
  resources :document_submissions, only: %i[index], path: "documentos-obispos" do
    member do
      patch :approve, path: "aprobar"
      patch :discard, path: "descartar"
      get "foto/:kind", action: :photo, as: :photo, constraints: { kind: /documento|retrato|formulario|autorizacion/ }
    end
  end
  resources :notifications, only: [ :index, :destroy ], path: "notificaciones" do
    collection do
      delete "limpiar" => "notifications#clear", as: :clear
      # La campanita pregunta por su número cuando vuelve de la caché de Turbo, donde viene congelado.
      get "campanita" => "notifications#count", as: :count
      # Lo de adentro del menú de la campanita: se pide al abrirlo, no en cada página.
      get "menu" => "notifications#menu", as: :menu
      # Abrir el menú de la campanita cuenta como leerlas, igual que abrir la página.
      patch "leidas" => "notifications#read", as: :read
      post "suscripcion" => "push_subscriptions#create", as: :push_subscription
      delete "suscripcion" => "push_subscriptions#destroy"
      post "suscripcion/prueba" => "push_subscriptions#send_test", as: :push_test
    end
  end
  resources :alerts, only: [ :index, :show, :new, :create, :destroy ], path: "alertas"
  resource :agenda, only: [ :show ], controller: "agenda"
  # El detalle de una actividad en el acordeón del teléfono: se pide al abrirlo (AgendaController#activity).
  get "agenda/detalles-del-dia" => "agenda#day_details", as: :agenda_day_details
  get "agenda/actividades/:id" => "agenda#activity", as: :agenda_activity
  get "agenda/actividades/:id/mapa" => "agenda_places#show", as: :agenda_activity_map
  get "agenda/comedor" => "dining_halls#show", as: :dining_halls
  patch "agenda/comedor" => "dining_halls#update"
  get "agenda/lugares" => "agenda_places#index", as: :agenda_places
  get "agenda/lugares/:key" => "agenda_places#edit", as: :agenda_place
  patch "agenda/lugares/:key" => "agenda_places#update"
  delete "agenda/lugares/:key" => "agenda_places#destroy"
  put "agenda/actividades/:activity_id/nota" => "activity_notes#update", as: :activity_note
  put "agenda/preparacion/:task_id" => "task_checks#update", as: :task_check
  get "agenda/quien-dirige" => "activity_leads#index", as: :activity_leads
  put "agenda/quien-dirige/:activity_id" => "activity_leads#update", as: :activity_lead
  get "agenda/correr" => "day_shifts#show", as: :day_shift
  post "agenda/correr" => "day_shifts#create"
  get "agenda/recuento/:activity_id" => "headcounts#show", as: :headcount
  get "agenda/recuento/:activity_id/:company_id" => "headcounts#edit", as: :headcount_company
  post "agenda/recuento/:activity_id/:company_id" => "headcounts#update"
  # A qué página de cada manual lleva cada actividad.
  resource :agenda_manual_links, only: %i[show update], path: "agenda/manual"
  resources :activities, only: [ :new, :create, :edit, :update, :destroy ], path: "actividades"
  get "novedades" => "changelog#index", as: :changelog
  # Manuales: los PDF del FSY (subirlos o quitarlos, por clase) y los enlaces a la Biblioteca del Evangelio.
  resource :manuals, only: :show, path: "manuales" do
    get :links, path: "enlaces"
    patch :links, action: :update_links, path: "enlaces"
  end
  constraints(kind: /joven|lideres/) do
    get "manuales/:kind/leer" => "manuals#read", as: :read_manual
    patch "manuales/:kind" => "manuals#upload", as: :upload_manual
    delete "manuales/:kind" => "manuals#remove", as: :remove_manual
  end
  # Videos del FSY (los bailes): los ve todos o solo el staff; los sube el acceso total, directo a R2.
  resources :videos, path_names: { new: "nuevo", edit: "editar" }
  resources :video_tutorials, path: "tutoriales", path_names: { new: "nuevo", edit: "editar" }
  # «Mi compañía» del joven; al consejero y al auxiliar los lleva a la suya (DashboardHelper#my_company_link).
  get "mi-compania" => "my_companies#show", as: :my_company
  get "instalar-app" => "install_sheets#show", as: :install_sheet
  patch "tema" => "themes#update", as: :theme
  resource :getting_started, only: :update, controller: "getting_started", path: "primeros-pasos"
  resource :settings, only: [ :show ] do
    patch :scan_windows
    patch :simple_mode
    patch :company_reveal
    patch :jovenes_reveal
    patch :view_as_access
    patch :tv_screen
    patch :meal_scanning
  end
  # Las compañías y las auxiliares en español, con su número y nombre (Company#to_param, docs/enlaces_legibles.md).
  # Las direcciones de antes (/companies/<id>, /auxiliar_companies/<id>) llevan a las nuevas.
  get "companies(/*rest)", to: redirect { |params, request| RouteRedirects.spanish("/companias", params[:rest], request) }, format: false
  get "auxiliar_companies(/*rest)", to: redirect { |params, request| RouteRedirects.spanish("/companias-auxiliares", params[:rest], request) }, format: false
  resources :auxiliar_companies, path: "companias-auxiliares", path_names: { new: "nueva", edit: "editar" } do
    member do
      post :assign_staff
      delete :remove_staff
    end
  end
  # El reparto de jóvenes en compañías (CompanyPlanner): la propuesta (?modo=todos, ?companias=, ?semilla=) y aplicarla.
  resource :company_plan, only: %i[show create], path: "companias/repartir"
  # Compañías sugeridas para un joven que se registra sin compañía (CompanySuggester): en su ficha y en el formulario.
  # Va antes de companias/:id, que si no se la tragaría.
  get "companias/sugerencias" => "company_suggestions#show", as: :company_suggestions
  resources :companies, path: "companias", path_names: { new: "nueva", edit: "editar" } do
    collection do
      get :overview, path: "vista-general"
    end
    member do
      post :assign_staff
      delete :remove_staff
    end
    # La lista de la noche de esta compañía (?genero=H|M): la pasa su consejero, la ven los del panel.
    resource :night_attendance, only: %i[show update], path: "asistencia-nocturna"
  end
  # Enfermería: el tablero en vivo, ingresar (o avisar que lo llevan), confirmar la entrada, dar de alta,
  # las notas de la ficha clínica y la ficha de cada joven con todas sus visitas.
  resources :infirmary_visits, only: %i[index new create destroy], path: "enfermeria", path_names: { new: "ingresar" } do
    member do
      patch :admit, path: "confirmar"
      patch :discharge, path: "alta"
    end
    resources :notes, only: :create, controller: "infirmary_notes", path: "notas"
  end
  get "enfermeria/fichas/:participant_id" => "infirmary_charts#show", as: :infirmary_chart
  # Cuartos: el tablero, la propuesta del ordenamiento (?semilla=, ?llegados=1) y aplicarla, y la configuración
  # del hotel (sus pasillos y cuartos). Van antes de cuartos/:id, que si no se las tragaría.
  resource :room_plan, only: %i[show create], path: "cuartos/ordenar"
  resources :room_conditions, only: %i[index create update destroy], path: "cuartos/ordenar/reglas"
  resources :room_rules, only: %i[index create destroy], path: "cuartos/reglas"
  resource :hotel_assignment, only: %i[show create], path: "cuartos/pasillos/asignacion"
  resources :hallways, except: :show, path: "cuartos/pasillos", path_names: { new: "nuevo", edit: "editar" } do
    post :load_layout, on: :collection, path: "cargar-hotel"
  end
  get "cuartos/mapa" => "room_maps#show", as: :room_map
  get "cuartos/mapa/buscar" => "room_maps#search", as: :room_map_search
  get "cuartos/mapa/:id" => "room_maps#room", as: :room_map_room
  patch "cuartos/mapa/:id/uso" => "room_maps#toggle_use", as: :room_map_room_use
  get "cuartos/cambiar/:participant_id" => "room_changes#show", as: :room_change
  post "cuartos/cambiar/:participant_id" => "room_changes#create"
  get "hotel" => redirect("/agenda"), as: :hotel
  namespace :hotel do
    resource :summary, only: :show, path: "resumen", controller: "summaries"
    get "mapa" => "maps#show", as: :map
    get "mapa/buscar" => "maps#search", as: :map_search
    get "mapa/:id" => "maps#room", as: :map_room
    resources :guests, only: :index, path: "jovenes"
    resources :meals, only: %i[show update], path: "comidas" do
      patch :close, on: :member, path: "cierre"
    end
    scope "comidas/:activity_id" do
      get "escaner" => "meal_scans#show", as: :meal_scanner
      post "escaner" => "meal_scans#create"
      get "padron" => "meal_scans#roster", as: :meal_roster
      get "avance" => "meal_scans#progress", as: :meal_progress
    end
    resources :accounts, only: %i[index create update destroy], path: "cuentas"
  end
  resources :bed_holds, only: %i[create destroy], path: "cuartos/camas-apartadas" do
    patch :assign, on: :member, path: "asignar"
  end
  resource :staff_room_list, only: %i[show create update], path: "cuartos/lista-staff"
  resources :rooms, only: %i[index show], path: "cuartos"
  # El panel: qué compañías ya pasaron la asistencia nocturna y quién falta.
  resources :night_attendances, only: :index, path: "asistencia-nocturna"
  # El seguimiento de las asignaciones delegadas; quien recibe una la confirma.
  resources :assignments, only: [ :index, :update, :destroy ], path: "asignaciones" do
    patch :confirm, on: :member, path: "confirmar"
  end
  # El QR de una ficha, para el diálogo «Mi QR» de la barra inferior (se pide al abrirlo).
  # La reserva: fichas guardadas fuera de la app, que solo acceso total ve, devuelve o borra.
  resources :reserves, only: %i[index create destroy], path: "reserva" do
    patch :restore, on: :member, path: "devolver"
  end
  get "participants/:participant_id/qr" => "participant_qrs#show", as: :participant_qr
  resources :registration_links, only: %i[index create], path: "autorregistro/enlaces" do
    member do
      patch :revoke
      get :poster, path: "cartel"
    end
  end
  resources :self_registrations, only: %i[index show], path: "autorregistro" do
    member do
      patch :approve
      patch :reject
    end
  end
  get "inscripcion/:token" => "self_registration_forms#show", as: :self_registration_form
  post "inscripcion/:token" => "self_registration_forms#create"
  get "inscripcion/:token/listo" => "self_registration_forms#done", as: :self_registration_form_done

  resources :participants do
      resources :assignments, only: [ :new, :create ], path: "asignaciones"
      # Crear la cuenta de la ficha (POST) o restablecerla (PATCH); en los dos casos le llega un enlace por correo.
      resource :account, only: %i[create update], controller: "participant_accounts", path: "cuenta"
      resource :document_photo, only: %i[show update destroy], controller: "participant_document_photos", path: "foto-documento"
      resource :event_attendance, only: %i[update], controller: "participant_event_attendances", path: "asistencia"
      get "permisos/:kind", to: "participant_permits#show", as: :permit, constraints: { kind: /formulario|autorizacion/ }
      patch "permisos/:kind", to: "participant_permits#update", constraints: { kind: /formulario|autorizacion/ }
      delete "permisos/:kind", to: "participant_permits#destroy", constraints: { kind: /formulario|autorizacion/ }
      collection do
        get :staff
        get :myprofile
      end
  end
end
