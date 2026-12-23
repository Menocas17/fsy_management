# La respuesta de una persona a una encuesta: una por persona (índice único) y sin editarla después.
# answers guarda, por el id de cada pregunta (Survey#fields), lo respondido: texto, número, fecha ISO, la opción
# o las opciones elegidas, "si"/"no", o los ids de los archivos subidos (uploads).
class SurveyResponse < ApplicationRecord
  belongs_to :survey
  belongs_to :participant

  has_many_attached :uploads

  FILE_TYPES = {
    "image/jpeg" => "JPG", "image/png" => "PNG", "image/webp" => "WebP", "image/heic" => "HEIC", "image/heif" => "HEIF",
    "application/pdf" => "PDF",
    "application/msword" => "Word", "application/vnd.openxmlformats-officedocument.wordprocessingml.document" => "Word",
    "application/vnd.ms-excel" => "Excel", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" => "Excel"
  }.freeze
  FILE_ACCEPT = FILE_TYPES.keys.join(",").freeze
  FILE_MAX = 10.megabytes
  MAX_FILES_PER_FIELD = 5
  SHORT_TEXT_MAX = 300
  LONG_TEXT_MAX = 5_000

  validates :participant_id, uniqueness: { scope: :survey_id, message: "ya respondió esta encuesta" }
  validate :survey_accepts_this_person, on: :create
  validate :answers_are_valid, on: :create
  before_create :store_files

  # Lo que llegó del formulario, pregunta por pregunta; lo que no es una pregunta de la encuesta se ignora.
  def assign_answers(raw)
    raw = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    @errors_by_field = {}
    @pending_files = {}
    self.answers = survey.fields.each_with_object({}) do |field, out|
      value = raw[field["id"]]
      if field["type"] == "file"
        @pending_files[field["id"]] = Array(value).select { |file| file.respond_to?(:content_type) && file.size.to_i.positive? }
      else
        out[field["id"]] = clean_value(field, value)
      end
    end.compact
  end

  # Errores por pregunta, para marcarlas en el formulario.
  def errors_by_field
    @errors_by_field || {}
  end

  def answer(field)
    answers[field["id"]]
  end

  def answered?(field)
    field["type"] == "file" ? files_for(field).any? : answer(field).present?
  end

  def files_for(field)
    ids = Array(answers[field["id"]])
    ids.empty? ? [] : uploads.select { |upload| ids.include?(upload.blob_id) }
  end

  # Cómo se lee una respuesta en la pantalla y en el Excel.
  def display_value(field)
    value = answer(field)
    case field["type"]
    when "multiple_choice" then Array(value).join(", ")
    when "yes_no" then { "si" => "Sí", "no" => "No" }[value]
    when "date" then (Date.iso8601(value).strftime("%d/%m/%Y") rescue value)
    when "number" then value.is_a?(Numeric) ? ActiveSupport::NumberHelper.number_to_delimited(value, delimiter: ",") : value
    when "file" then files_for(field).map { |upload| upload.filename.to_s }.join(", ")
    else value
    end.presence
  end

  private
    def clean_value(field, value)
      case field["type"]
      when "multiple_choice" then Array(value).map(&:to_s) & field["options"]
      when "number" then parse_number(value)
      when "date" then parse_date(value)
      else value.is_a?(Array) ? nil : value.to_s.strip.presence
      end
    end

    def parse_number(value)
      text = value.to_s.strip.delete(",")
      return if text.empty?
      return text unless text.match?(/\A-?\d+(\.\d+)?\z/)

      number = BigDecimal(text)
      number.frac.zero? ? number.to_i : number.to_f
    end

    # El formulario manda dd/mm/aaaa (date_input); también se acepta aaaa-mm-dd.
    def parse_date(value)
      text = value.to_s.strip
      return if text.empty?

      date = Date.strptime(text, "%d/%m/%Y") rescue (Date.iso8601(text) rescue nil)
      date ? date.iso8601 : text
    end

    def survey_accepts_this_person
      return if survey.nil? || participant.nil?

      errors.add(:base, "Esta encuesta ya no recibe respuestas.") unless survey.accepting_responses?
      errors.add(:base, "Esta encuesta no es para ti.") unless survey.aimed_at?(participant)
    end

    def answers_are_valid
      return if survey.nil?

      survey.fields.each do |field|
        message = field_error(field)
        next unless message

        errors_by_field[field["id"]] = message
        errors.add(:base, "«#{field['label'].truncate(60)}» #{message}")
      end
    end

    def field_error(field)
      value = answers[field["id"]]
      files = Array(@pending_files&.dig(field["id"]))
      present = field["type"] == "file" ? files.any? : value.present?
      return "es obligatoria." if field["required"] && !present
      return unless present

      case field["type"]
      when "short_text" then "es muy larga (máximo #{SHORT_TEXT_MAX} letras)." if value.length > SHORT_TEXT_MAX
      when "long_text" then "es muy larga (máximo #{LONG_TEXT_MAX} letras)." if value.length > LONG_TEXT_MAX
      when "number" then "tiene que ser un número." unless value.is_a?(Numeric)
      when "date" then "tiene que ser una fecha (día/mes/año)." unless value.match?(/\A\d{4}-\d{2}-\d{2}\z/)
      when "single_choice" then "no es una de las opciones." unless field["options"].include?(value)
      when "yes_no" then "tiene que ser sí o no." unless %w[si no].include?(value)
      when "file" then file_error(files)
      end
    end

    def file_error(files)
      return "admite como mucho #{MAX_FILES_PER_FIELD} archivos." if files.size > MAX_FILES_PER_FIELD
      return "tiene que ser una imagen, un PDF, un Word o un Excel." if files.any? { |file| !FILE_TYPES.key?(detect_type(file)) }

      "tiene un archivo de más de #{FILE_MAX / 1.megabyte} MB." if files.any? { |file| file.size > FILE_MAX }
    end

    # Por el contenido del archivo, no por lo que diga el navegador.
    def detect_type(file)
      io = file.respond_to?(:tempfile) ? file.tempfile : file
      Marcel::MimeType.for(io, name: file.original_filename).tap { io.rewind }
    end

    # Ya validado: se suben los archivos y cada pregunta guarda los ids de los suyos.
    def store_files
      (@pending_files || {}).each do |field_id, files|
        next if files.empty?

        blobs = files.map do |file|
          ActiveStorage::Blob.create_and_upload!(io: file, filename: file.original_filename,
                                                 content_type: detect_type(file))
        end
        uploads.attach(blobs)
        answers[field_id] = blobs.map(&:id)
      end
    end
end
