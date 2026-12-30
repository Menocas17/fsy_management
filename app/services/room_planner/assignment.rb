class RoomPlanner
  module Assignment
    module_function

    def call(costs)
      size = costs.size
      rows, columns = Array.new(size + 1, 0), Array.new(size + 1, 0)
      owner, previous = Array.new(size + 1, 0), Array.new(size + 1, 0)
      (1..size).each do |row|
        owner[0] = row
        column = 0
        least = Array.new(size + 1, Float::INFINITY)
        used = Array.new(size + 1, false)
        until owner[column].zero?
          used[column] = true
          current = owner[column]
          (1..size).each do |other|
            next if used[other]

            reduced = costs[current - 1][other - 1] - rows[current] - columns[other]
            least[other], previous[other] = reduced, column if reduced < least[other]
          end
          following = (1..size).reject { |other| used[other] }.min_by { |other| least[other] }
          delta = least[following]
          (0..size).each do |other|
            if used[other]
              rows[owner[other]] += delta
              columns[other] -= delta
            else
              least[other] -= delta
            end
          end
          column = following
        end
        until column.zero?
          owner[column] = owner[previous[column]]
          column = previous[column]
        end
      end
      (1..size).to_h { |column| [ owner[column] - 1, column - 1 ] }
    end
  end
end
