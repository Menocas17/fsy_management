class JovenesReset
  COUNTS = {
    "Fichas de jóvenes" => -> { jovenes.count },
    "Sus cuentas" => -> { User.where(participant_id: jovenes.select(:id)).count },
    "Sus fotos" => -> { avatars.count },
    "Sus llegadas registradas" => -> { Checkin.where(participant_id: jovenes.select(:id)).count },
    "Sus visitas a enfermería" => -> { InfirmaryVisit.where(participant_id: jovenes.select(:id)).count },
    "Sus asignaciones" => -> { Assignment.where(participant_id: jovenes.select(:id)).count },
    "Sus marcas de asistencia nocturna" => -> { NightAttendanceMark.where(participant_id: jovenes.select(:id)).count }
  }.freeze

  KEPT = {
    "Staff" => -> { Participant.where.not(rol: :joven).count },
    "Compañías" => -> { Company.count },
    "Compañías auxiliares" => -> { AuxiliarCompany.count },
    "Jóvenes en la reserva" => -> { Participant.in_reserve.joven.count },
    "Jóvenes de práctica (tutorial)" => -> { Participant.unscoped.where(practice: true).count }
  }.freeze

  def self.jovenes = Participant.joven
  def self.avatars = ActiveStorage::Attachment.where(record_type: "Participant", name: "avatar", record_id: jovenes.select(:id))
  def self.counts = COUNTS.transform_values(&:call)
  def self.kept = KEPT.transform_values(&:call)

  def initialize(out: $stdout, purge_photos: Rails.env.production?)
    @out = out
    @purge_photos = purge_photos
  end

  def run
    total = self.class.jovenes.count
    ActiveRecord::Base.transaction do
      self.class.avatars.delete_all unless @purge_photos
      User.where(superadmin: true, participant_id: self.class.jovenes.select(:id)).update_all(participant_id: nil)
      self.class.jovenes.find_each(&:destroy!)
      AuditLog.create!(actor_name: "Administrador del sistema", action: "deleted", category: :participantes,
                       summary: "Borró a todos los jóvenes (#{total}) para volver a cargarlos")
    end
    @out.puts "Listo: #{total} jóvenes borrados.",
              (@purge_photos ? "Sus fotos se borran de R2 en segundo plano." : "Sus fotos se soltaron sin borrar los archivos."),
              "Ya puedes cargar el Excel en Reportes › Carga masiva (/carga-de-participantes/subir)."
    total
  end
end
