class InfirmaryVisit < ApplicationRecord
  belongs_to :participant
  belongs_to :announced_by, class_name: "Participant", optional: true
  belongs_to :admitted_by, class_name: "Participant", optional: true
  belongs_to :discharged_by, class_name: "Participant", optional: true
  has_many :notes, -> { order(:created_at, :id) }, class_name: "InfirmaryNote", dependent: :delete_all

  enum :status, { en_camino: 0, adentro: 1, alta: 2 }
  enum :reason, { fiebre: 0, malestar: 1, lesion: 2, alergia: 3, otro: 4 }, prefix: true
  enum :disposition, { regreso: 0, casa: 1, hospital: 2 }, prefix: true

  REASON_LABELS = { "fiebre" => "Fiebre", "malestar" => "Malestar", "lesion" => "Golpe o lesión", "alergia" => "Alergia",
                    "otro" => "Otro" }.freeze
  DISPOSITION_LABELS = { "regreso" => "Volvió a su compañía", "casa" => "Se fue a casa", "hospital" => "Lo llevaron al hospital" }.freeze
  STAFF_DISPOSITION_LABELS = DISPOSITION_LABELS.merge("regreso" => "Volvió a sus actividades").freeze

  validates :reason, presence: { message: "elige el motivo" }
  validates :reason_detail, presence: { message: "escribe qué pasó" }, if: :reason_otro?
  validates :reason_detail, :discharge_notes, length: { maximum: 1000 }
  validates :disposition, presence: { message: "elige cómo salió" }, if: :alta?
  validate :one_open_visit_per_person, on: :create

  normalizes :reason_detail, :discharge_notes, with: ->(text) { text.strip.presence }

  after_commit -> { broadcast_refresh_later_to "infirmary" }

  scope :outside_reserve, -> { joins(:participant) }
  scope :ongoing, -> { where(discharged_at: nil) }
  scope :admitted_on, ->(date) { where(admitted_at: date.all_day) }
  scope :discharged_between, ->(range) { alta.where(discharged_at: range) }

  def self.announce(participant, by:, reason:, detail: nil)
    new(participant: participant, status: :en_camino, reason: reason.presence, reason_detail: detail,
        announced_at: Time.current, announced_by: by, announced_by_name: name_of(by))
  end

  def self.admit_directly(participant, by:, reason:, detail: nil)
    new(participant: participant, status: :adentro, reason: reason.presence, reason_detail: detail,
        admitted_at: Time.current, admitted_by: by, admitted_by_name: name_of(by))
  end

  def self.name_of(participant)
    participant&.full_name || "Administrador del sistema"
  end

  # El aviso va fuera del rescue: si fallara, la visita ya quedó guardada.
  def start
    begin
      save!
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
      errors.add(:base, "#{participant.full_name} ya está en enfermería") if errors.empty?
      return false
    end
    InfirmaryNotifier.admitted(self) if adentro?
    true
  end

  def admit!(by:)
    admitted = with_lock do
      next false unless en_camino?

      update!(status: :adentro, admitted_at: Time.current, admitted_by: by, admitted_by_name: self.class.name_of(by))
    end
    InfirmaryNotifier.admitted(self) if admitted
    admitted
  end

  def discharge(by:, disposition:, notes: nil)
    discharged = with_lock do
      if adentro?
        assign_attributes(status: :alta, discharged_at: Time.current, discharged_by: by, discharged_by_name: self.class.name_of(by),
                          disposition: (disposition if self.class.dispositions.key?(disposition.to_s)), discharge_notes: notes)
        save
      else
        errors.add(:base, "Esa visita ya no está abierta")
        false
      end
    end
    InfirmaryNotifier.discharged(self) if discharged
    discharged
  end

  def started_at
    admitted_at || announced_at
  end

  def reason_label
    REASON_LABELS.fetch(reason.to_s, "Sin motivo")
  end

  def disposition_label
    disposition_labels[disposition.to_s]
  end

  def disposition_labels
    participant.joven? ? DISPOSITION_LABELS : STAFF_DISPOSITION_LABELS
  end

  def care_team
    return company_team(participant.company) - [ participant ] if participant.joven?

    (staff_team + Participant.coordinador.to_a).uniq - [ participant ]
  end

  def care_team_label
    return "sus consejeros y coordinadores auxiliares" if participant.joven?

    case participant.rol
    when "consejero" then staff_company ? "el otro consejero de su compañía, sus coordinadores auxiliares y los coordinadores" : "los coordinadores"
    when "auxiliar", "consejero_asistente" then "los demás de su compañía auxiliar y los coordinadores"
    when "logistica" then "los directores de logística y los coordinadores"
    else "los coordinadores"
    end
  end

  def entry_alert
    return if admitted_at.nil?

    Alert.source_enfermeria.where(link_path: Rails.application.routes.url_helpers.infirmary_chart_path(participant))
         .where(created_at: admitted_at..(discharged_at || Time.current)).order(:created_at).first
  end

  private
    def company_team(company)
      return [] if company.nil?

      (company.counselors.to_a + branch_team(company.auxiliar_company)).uniq
    end

    def branch_team(branch)
      branch&.auxiliars.to_a + branch&.assistant_counselors.to_a
    end

    def staff_company
      participant.companies.first || participant.company
    end

    def staff_team
      case participant.rol
      when "consejero" then company_team(staff_company)
      when "auxiliar", "consejero_asistente" then branch_team(participant.auxiliar_companies.first)
      when "logistica" then Participant.director_logistica.to_a
      else []
      end
    end

    def one_open_visit_per_person
      return if participant.nil? || alta?

      errors.add(:base, "#{participant.full_name} ya está en enfermería") if self.class.ongoing.exists?(participant_id: participant.id)
    end
end
