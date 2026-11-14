# El formulario «Confirmación de correo electrónico» de los consejeros (nombre completo, correo y teléfono, el Excel
# que baja Google Forms) contra las fichas: a quien se encuentra y escribió otro correo se le cambia el de su ficha,
# que es al que después le llega su cuenta (AccountInvitations). Quien no llenó el formulario se queda con el suyo.
# Lo corre `bin/rails 'correo:confirmar[archivo.xlsx]'`, que primero solo muestra qué cambiaría.
#
# - Se busca entre los consejeros por el teléfono (sus últimos 8 dígitos) y el nombre tiene que cuadrar; si el
#   teléfono no da con nadie, por el nombre, solo si un único consejero cuadra.
# - Quien ya tiene cuenta y ya entró se salta: su correo ya funciona. Con cuenta sin entrar, se cambia la ficha y
#   se avisa: el correo de la cuenta no cambia solo (se arregla con «Restablecer contraseña › A otro correo»).
# - Si alguien respondió dos veces, cuenta la última respuesta.
class EmailConfirmations
  class UnreadableFile < StandardError; end

  EMAIL = /\A[^@\s]+@[^@\s]+\.[a-z]{2,}\z/i
  # Dominios mal escritos que se ven a menudo: no se guardan, se listan para revisarlos.
  SUSPICIOUS_DOMAINS = %w[gomail.com gmial.com gmai.com gmail.co gmal.com gmil.com gamil.com hotmial.com hotmal.com
                          hotmail.co yaho.com outlok.com].to_set.freeze
  # Los grandes solo con sus terminaciones reales: «gmail.comrbanizacion» es un correo pegado a otra cosa.
  KNOWN_PROVIDERS = /\A(?:gmail|googlemail|hotmail|outlook|live|yahoo|icloud)\./
  KNOWN_DOMAINS = %w[gmail.com googlemail.com hotmail.com hotmail.es outlook.com outlook.es live.com yahoo.com yahoo.es
                     icloud.com].to_set.freeze

  def self.suspicious?(email)
    domain = email.to_s.split("@").last.to_s
    SUSPICIOUS_DOMAINS.include?(domain) || (domain.match?(KNOWN_PROVIDERS) && !KNOWN_DOMAINS.include?(domain)) ||
      domain.split(".").last.to_s.length > 6
  end

  Row = Struct.new(:number, :name, :email, :phone, keyword_init: true)
  Result = Struct.new(:row, :participant, :status, :detail, keyword_init: true)

  # Cada respuesta con lo que pasaría: status es uno de STATUSES.
  STATUSES = {
    update: "Se les cambia el correo de la ficha",
    update_by_name: "Se les cambia el correo (encontrados por el nombre: el teléfono no coincidía)",
    account_pending: "Se les cambia la ficha, pero ya tienen cuenta sin entrar: el enlace fue al correo anterior",
    same: "Ya tenían ese correo",
    signed_in: "Ya tienen cuenta y ya entraron: se saltan",
    suspicious: "El correo parece mal escrito: no se guarda, revísalo",
    invalid: "El correo no es válido: no se guarda",
    taken: "Ese correo ya es de otra cuenta o de otro consejero: no se guarda",
    name_mismatch: "El teléfono es de un consejero, pero el nombre no cuadra: revísalo a mano",
    not_found: "No se encontró a ningún consejero"
  }.freeze
  CHANGES = %i[update update_by_name account_pending].freeze

  attr_reader :results

  def initialize(path)
    @rows = read(path)
    @counselors = Participant.consejero.includes(:user).to_a
    @results = @rows.map { |row| evaluate(row) }
  end

  def changes
    results.select { |result| CHANGES.include?(result.status) }
  end

  def by_status
    results.group_by(&:status).sort_by { |status, _| STATUSES.keys.index(status) }
  end

  def run
    Participant.transaction do
      changes.each do |result|
        participant = result.participant
        before = participant.email_address
        participant.update_columns(contact_info: participant.contact_info.to_h.merge("email_address" => result.row.email),
                                   updated_at: Time.current)
        AuditLog.create!(actor_name: "Administrador del sistema", action: "updated", category: :participantes,
                         target_type: "Participant", target_id: participant.id, target_name: participant.full_name,
                         summary: "Cambió el correo de #{participant.full_name} de #{before.presence || "(vacío)"} a " \
                                  "#{result.row.email}, según el formulario de confirmación de correo")
      end
    end
    changes.size
  end

  def self.digits(phone)
    phone.to_s.sub(/\.0\z/, "").gsub(/\D/, "").last(8).presence
  end

  def self.words(name)
    ImportRowEvaluator.normalize(name).gsub(/[^a-z ]+/, " ").split
  end

  # El nombre del formulario y el de la ficha son de la misma persona si el más corto (de dos palabras o más) está
  # completo dentro del otro: «David Calero» y «David Ezequiel Calero Pérez».
  def self.same_person?(form_name, participant)
    short, long = [ words(form_name), words(participant.full_name) ].sort_by(&:size)
    short.size >= 2 && (short - long).empty?
  end

  private
    def read(path)
      sheet = Roo::Spreadsheet.open(path.to_s, extension: :xlsx).sheet(0)
      headers = sheet.row(sheet.first_row).map { |cell| ImportRowEvaluator.normalize(cell) }
      name = headers.index { _1.include?("nombre") }
      email = headers.index { _1.include?("correo") }
      phone = headers.index { _1.include?("telefono") || _1.include?("celular") }
      raise UnreadableFile, "No encuentro las columnas de nombre, correo y teléfono en la primera fila." if [ name, email, phone ].any?(&:nil?)

      rows = ((sheet.first_row + 1)..sheet.last_row.to_i).filter_map do |number|
        cells = sheet.row(number)
        next if cells[email].blank? && cells[name].blank?

        Row.new(number: number, name: cells[name].to_s.squish, email: cells[email].to_s.strip.downcase.delete(" "),
                phone: self.class.digits(cells[phone]))
      end
      # La última respuesta de cada persona (por teléfono, o por nombre si no lo puso).
      rows.reverse.uniq { |row| row.phone || self.class.words(row.name).join(" ") }.reverse
    rescue Roo::Error, Zip::Error, IOError, ArgumentError => error
      raise UnreadableFile, "No se pudo leer el archivo (#{error.class}). Usa el .xlsx que baja Google Forms."
    end

    def evaluate(row)
      result = ->(status, participant = nil, detail = nil) { Result.new(row: row, participant: participant, status: status, detail: detail) }

      by_phone = row.phone && @counselors.select { |person| self.class.digits(person.phone_number) == row.phone }
      participant = by_phone&.find { |person| self.class.same_person?(row.name, person) }
      if participant.nil? && by_phone.present?
        return result.(:name_mismatch, by_phone.first, "en la ficha: #{by_phone.map(&:full_name).join(", ")}")
      end

      found_by_name = false
      if participant.nil?
        matches = @counselors.select { |person| self.class.same_person?(row.name, person) }
        return result.(:not_found, nil, (matches.size > 1 ? "#{matches.size} consejeros con ese nombre" : nil)) unless matches.one?

        participant = matches.first
        found_by_name = true
      end

      current = participant.email_address.to_s.strip.downcase
      return result.(:signed_in, participant, participant.user.email_address) if participant.user&.signed_in_before?
      return result.(:same, participant) if current == row.email
      return result.(:invalid, participant) unless row.email.match?(EMAIL)
      return result.(:suspicious, participant) if self.class.suspicious?(row.email)
      return result.(:taken, participant) if taken?(row.email, participant)
      return result.(:account_pending, participant, "cuenta: #{participant.user.email_address}") if participant.user

      result.(found_by_name ? :update_by_name : :update, participant, "antes: #{current.presence || "(vacío)"}")
    end

    def taken?(email, participant)
      User.where(email_address: email).where.not(participant_id: participant.id).exists? ||
        @counselors.any? { |person| person != participant && person.email_address.to_s.strip.downcase == email }
    end
end
