class AddUniqueLeadershipIndexToParticipants < ActiveRecord::Migration[8.1]
  ROLES = "rol IN (0, 1, 7)".freeze

  def up
    duplicates = select_value(<<~SQL).to_i
      SELECT count(*) FROM (
        SELECT 1 FROM participants WHERE #{ROLES} AND gender IS NOT NULL GROUP BY rol, gender HAVING count(*) > 1
      ) dupes
    SQL
    if duplicates.positive?
      say "Hay #{duplicates} rol(es) de dirección repetidos por género: corrígelos y vuelve a correr esta migración."
      return
    end

    add_index :participants, %i[rol gender], unique: true, where: "#{ROLES} AND gender IS NOT NULL",
                                              name: "index_participants_one_leader_per_gender"
  end

  def down
    remove_index :participants, name: "index_participants_one_leader_per_gender", if_exists: true
  end
end
