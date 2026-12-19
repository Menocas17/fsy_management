require "roo"

# Carga masiva de participantes desde un Excel. Las cabeceras se reconocen sin importar mayúsculas,
# acentos ni espacios, así que el archivo real del registro debería entrar sin retoques; si trae otras
# columnas, se agregan a HEADERS y listo. El archivo oficial de la Iglesia (el que baja el sitio de FSY) entra
# tal cual: sus títulos están en HEADERS y la fila de títulos se busca aunque arriba venga una fila vacía.
#
# Cada carga queda guardada (ParticipantImport) con una fila por persona: las limpias entran directo y
# las que traen un problema o un aviso quedan en espera, fuera de la base, hasta resolverlas a mano en su
# informe. Qué es un problema lo decide ImportRowEvaluator.
class ParticipantImporter
  class UnreadableFile < StandardError; end

  HEADERS = {
    "nombre" => :first_name, "nombres" => :first_name, "primer nombre" => :first_name, "nombre de pila" => :first_name,
    "apellido" => :last_name, "apellidos" => :last_name, "segundo nombre" => :last_name,
    "nombre que se prefiere" => :preferred_name, "nombre preferido" => :preferred_name,
    "edad" => :age,
    "cumpleanos" => :birth_date, "fecha de nacimiento" => :birth_date,
    # «Fecha» es la de inscripción en el archivo de la Iglesia: «7/2/2026, 12:43:05 PM», mes primero.
    "fecha de inscripcion" => :date_of_inscription, "fecha" => :date_of_inscription,
    "estado" => :registration_status, "estado de inscripcion" => :registration_status,
    "genero" => :gender, "sexo" => :gender,
    "estaca" => :stake, "nombre de la estaca o distrito" => :stake, "estaca o distrito" => :stake,
    "barrio" => :ward, "rama" => :ward, "nombre del barrio o rama" => :ward, "barrio o rama" => :ward,
    "nombre del obispo" => :bishop_name, "obispo" => :bishop_name,
    "correo electronico del obispo" => :bishop_email, "correo del obispo" => :bishop_email,
    "camisa" => :shirt_number, "talla" => :shirt_number, "talla de camisa" => :shirt_number,
    "talla de camiseta" => :shirt_number, "camiseta" => :shirt_number,
    # «Tipo» («Participante») del archivo de la Iglesia: el rol solo si no viene la columna «Rol».
    "rol" => :rol, "tipo" => :participant_type,
    "cedula" => :identity_document, "identificacion" => :identity_document, "documento" => :identity_document,
    "cuarto" => :room, "habitacion" => :room,
    # «Compañía real»: la columna que agrega quien arma las compañías sobre el archivo de la Iglesia.
    "compania" => :company_number, "numero de compania" => :company_number, "compania real" => :company_number,
    "compania asignada" => :company_number,
    "compania auxiliar" => :auxiliar_company, "auxiliar asignada" => :auxiliar_company,
    "area" => :logistics_area, "area de logistica" => :logistics_area,
    "telefono" => :phone_number, "celular" => :phone_number,
    "correo" => :email_address, "email" => :email_address, "correo electronico" => :email_address,
    "contacto de emergencia" => :emergency_contact_name, "nombre del contacto 1" => :emergency_contact_name,
    "telefono de emergencia" => :emergency_contact_number, "telefono del contacto 1" => :emergency_contact_number,
    "correo electronico del contacto 1" => :emergency_contact_email,
    "parentesco" => :emergency_contact_relation,
    "nombre del contacto 2" => :emergency_contact_2_name, "telefono del contacto 2" => :emergency_contact_2_number,
    "correo electronico del contacto 2" => :emergency_contact_2_email,
    "informacion medica" => :medical_information,
    # Las planillas viejas traen alergias y medicinas aparte: se juntan en la información médica.
    "alergias" => :allergies,
    "medicinas" => :medicines, "medicamentos" => :medicines,
    "dieta" => :diet, "informacion alimentaria" => :diet,
    "informacion emocional" => :emotional_information,
    "notas" => :additional_instructions, "observaciones" => :additional_instructions
  }.freeze

  attr_reader :import, :fatal

  # Hasta qué fila se busca la de los títulos.
  HEADER_SEARCH_ROWS = 10

  # role: el rol de todas las filas, diga lo que diga el archivo (la carga de consejeros).
  # default_role: el de las filas sin «Rol» (la carga de staff), en vez de joven.
  def initialize(file, uploaded_by: nil, role: nil, default_role: nil)
    @file = file
    @uploaded_by = uploaded_by
    @role = role
    @default_role = default_role
  end

  def call
    rows = self.rows
    @import = ParticipantImport.create!(filename: filename, uploaded_by: @uploaded_by,
                                        uploaded_by_name: @uploaded_by&.full_name || "Administrador del sistema")
    rows.each { |number, values| process(values, number) }
    self
  rescue UnreadableFile => error
    @fatal = error.message
    self
  end

  # Las filas con algo, como las entiende la carga: [[número de fila, { first_name: "Ana", … }], …].
  # La siembra de datos de prueba (EventSeed) las lee sin pasar por la carga.
  def rows
    sheet = open_sheet
    header_row, headers = find_headers(sheet)
    raise UnreadableFile, "El archivo no tiene ninguna columna reconocible (revisa la fila de los títulos)." if headers.nil?

    @columns = headers.keys
    ((header_row + 1)..sheet.last_row.to_i).filter_map do |number|
      row = sheet.row(number)
      values = headers.transform_values { |index| clean(row[index]) }
      [ number, values ] unless values.values.all?(&:blank?)
    end
  end

  # Las columnas reconocidas del archivo ([:first_name, :company_number, …]), sin leer sus filas: la carga de
  # compañías la usa para saber si le subieron solo compañías o jóvenes con su compañía. Vacío si no se lee.
  def columns
    @columns ||= find_headers(open_sheet)&.last&.keys || []
  rescue UnreadableFile
    []
  end

  private
    def open_sheet
      Roo::Spreadsheet.open(path_for(@file), extension: extension_for(@file)).sheet(0)
    rescue StandardError => error
      raise UnreadableFile, "No se pudo leer el archivo (#{error.class}). Sube un .xlsx o un .csv."
    end

    def path_for(file)
      file.respond_to?(:tempfile) ? file.tempfile.path : file.to_s
    end

    def filename
      @file.respond_to?(:original_filename) ? @file.original_filename : File.basename(@file.to_s)
    end

    def extension_for(file)
      name = file.respond_to?(:original_filename) ? file.original_filename : file.to_s
      File.extname(name).delete(".").downcase.presence&.to_sym || :xlsx
    end

    # La primera fila con alguna columna reconocida, y sus columnas: [número de fila, { first_name: 0, … }].
    def find_headers(sheet)
      first = sheet.first_row or return
      (first..[ sheet.last_row.to_i, first + HEADER_SEARCH_ROWS - 1 ].min).each do |number|
        headers = map_headers(sheet.row(number))
        return [ number, headers ] if headers.any?
      end
      nil
    end

    # Posición de cada columna reconocida: { first_name: 0, age: 1, ... }
    def map_headers(row)
      row.each_with_index.each_with_object({}) do |(cell, index), found|
        key = HEADERS[ImportRowEvaluator.normalize(cell)]
        found[key] ||= index if key
      end
    end

    def process(values, number)
      values[:rol] = @role if @role
      values[:rol] ||= @default_role if @default_role
      evaluation = ImportRowEvaluator.new(values).evaluate
      participant = evaluation.clean? && evaluation.apply!(reevaluate: false)
      if participant
        @import.rows.create!(row_number: number, values: values, status: :imported, participant: participant)
      else
        @import.rows.create!(row_number: number, values: values, status: :pending, issues: evaluation.issues)
      end
    end

    # Texto sin espacios de más; un número entero de Excel (15.0, 88881111.0) sin su «.0»; una fecha, ISO.
    def clean(value)
      case value
      when String then value.strip.presence
      when Date, Time then value.to_date.iso8601
      when Float then value == value.floor ? value.to_i : value
      else value
      end
    end
end
