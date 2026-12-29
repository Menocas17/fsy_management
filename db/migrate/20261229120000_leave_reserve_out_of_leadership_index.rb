class LeaveReserveOutOfLeadershipIndex < ActiveRecord::Migration[8.1]
  NAME = "index_participants_one_leader_per_gender".freeze
  WHERE = "rol IN (0, 1, 7) AND gender IS NOT NULL".freeze

  def up
    replace_index("#{WHERE} AND reserved_at IS NULL")
  end

  def down
    replace_index(WHERE)
  end

  private
    def replace_index(where)
      # Sin el índice viejo hay repetidos sin corregir (AddUniqueLeadershipIndexToParticipants) y crear este tumbaría el deploy.
      return unless index_name_exists?(:participants, NAME)

      remove_index :participants, name: NAME
      add_index :participants, %i[rol gender], unique: true, where: where, name: NAME
    end
end
