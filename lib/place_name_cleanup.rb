# Pasa por PlaceName las fichas que ya están: la estaca y el barrio escritos a mano (other_stake / other_ward) y el
# obispo, que además queda con un solo nombre por persona (BishopDirectory): «Guillermo Torres» y «Guillermo José
# Torres Molina» pasan a ser el más completo, y a quien no tenía el correo del obispo se le pone el de su grupo.
# Lo corre `bin/rails datos:normalizar_lugares`, que primero solo muestra qué cambiaría.
class PlaceNameCleanup
  attr_reader :changes

  def initialize
    @people = Participant.unscoped.where(practice: false).order(:created_at, :id).to_a
    @changes = {}
    scan
  end

  # Lo que cambia en un campo, agrupado: { "antes" => ["después", fichas] }, el más repetido primero.
  def summary(field)
    tally = Hash.new(0)
    changes.each_value { |change| tally[[ change[field][0], change[field][1] ]] += 1 if change[field] }
    tally.sort_by { |(before, _), count| [ -count, before.to_s ] }.map { |(before, after), count| [ before, after, count ] }
  end

  # Los obispos que se juntaron: [[nombre que queda, [formas que tenía]], …], solo los que tenían más de una.
  def merged_bishops
    @merged_bishops ||= BishopDirectory.new(@people).groups.filter_map do |group|
      variants = group.people.map { _1.bishop_name.to_s.squish }.uniq
      [ group.name, variants ] if variants.size > 1 || variants.first != group.name
    end
  end

  def run
    return 0 if changes.empty?

    Participant.transaction do
      changes.each do |participant, change|
        info = participant.contact_info.to_h
        info["bishop_name"] = change[:bishop_name][1] if change[:bishop_name]
        info["bishop_email"] = change[:bishop_email][1] if change[:bishop_email]
        columns = { contact_info: info, updated_at: Time.current }
        columns[:other_stake] = change[:other_stake][1] if change[:other_stake]
        columns[:other_ward] = change[:other_ward][1] if change[:other_ward]
        participant.update_columns(columns)
      end
      AuditLog.create!(actor_name: "Administrador del sistema", action: "updated", category: :participantes,
                       summary: "Normalizó la estaca, el barrio y el obispo de #{changes.size} fichas (estaca/barrio en español, " \
                                "«N/A» vacío y un solo nombre por obispo)")
    end
    changes.size
  end

  private
    def scan
      bishops = {}
      BishopDirectory.new(@people).groups.each do |group|
        group.people.each { |person| bishops[person.id] = group }
      end

      @people.each do |person|
        group = bishops[person.id]
        wanted = {
          other_stake: PlaceName.stake(person.other_stake),
          other_ward: PlaceName.ward(person.other_ward),
          bishop_name: group ? group.name : PlaceName.bishop_name(person.bishop_name),
          bishop_email: PlaceName.email(person.bishop_email) || group&.email
        }
        change = wanted.each_with_object({}) do |(field, after), found|
          before = person.public_send(field)
          found[field] = [ before, after ] if before.presence != after.presence
        end
        @changes[person] = change if change.any?
      end
    end
end
