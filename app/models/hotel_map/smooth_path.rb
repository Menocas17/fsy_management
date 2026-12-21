# Las capas del plano se trazaron del PDF como polígonos de puntos enteros, sin una sola curva: cada vuelta de un
# andén, la piscina o la cancha salía en escalones. Esto las redibuja finas: quita los escalones (Douglas-Peucker
# con la tolerancia de la capa), deja en punta las esquinas de verdad (las que giran más de CORNER grados) y
# redondea las demás con una curva cuadrática entre los puntos medios de sus lados. Solo cambia el dibujo; el
# trazo original queda en el JSON.
class HotelMap
  module SmoothPath
    CORNER = 62

    module_function

    def call(d, tolerance:)
      d.scan(/M[^M]*/).map { |subpath| draw(ring(points(subpath), tolerance)) }.join
    end

    def points(subpath)
      subpath.scan(/-?\d+(?:\.\d+)?/).map(&:to_f).each_slice(2).to_a
    end

    # El anillo simplificado: se parte en el punto más lejano del primero para simplificar dos tramos abiertos.
    def ring(points, tolerance)
      points = points.chunk_while { |a, b| a == b }.map(&:first)
      points.pop while points.size > 1 && points.last == points.first
      return points if points.size < 4

      far = (1...points.size).max_by { |index| distance(points[index], points[0]) }
      simplify(points[0..far], tolerance)[0..-2] + simplify(points[far..] + [ points[0] ], tolerance)[0..-2]
    end

    def simplify(points, tolerance)
      return points if points.size < 3

      index, farthest = 0, 0
      (1...points.size - 1).each do |k|
        gap = segment_distance(points[k], points.first, points.last)
        index, farthest = k, gap if gap > farthest
      end
      return [ points.first, points.last ] if farthest <= tolerance

      simplify(points[0..index], tolerance)[0..-2] + simplify(points[index..], tolerance)
    end

    def draw(points)
      count = points.size
      return "M#{points.map { |point| format(point) }.join("L")}Z" if count < 3

      # Se vuelve al primer punto para cerrar su curva; si es una esquina, la Z ya lo cierra.
      commands = (0..count).map do |step|
        index = step % count
        point, before, after = points[index], points[index - 1], points[(index + 1) % count]
        move = step.zero? ? "M" : "L"
        if turn(before, point, after) > CORNER
          step == count ? "" : "#{move}#{format(point)}"
        else
          "#{move}#{format(middle(before, point))}Q#{format(point)} #{format(middle(point, after))}"
        end
      end
      commands.join + "Z"
    end

    def turn(a, b, c)
      angle = (Math.atan2(c[1] - b[1], c[0] - b[0]) - Math.atan2(b[1] - a[1], b[0] - a[0])).abs % (2 * Math::PI)
      angle = 2 * Math::PI - angle if angle > Math::PI
      angle * 180 / Math::PI
    end

    def distance(a, b) = Math.hypot(a[0] - b[0], a[1] - b[1])

    def segment_distance(point, a, b)
      dx, dy = b[0] - a[0], b[1] - a[1]
      length = dx * dx + dy * dy
      return distance(point, a) if length.zero?

      t = (((point[0] - a[0]) * dx + (point[1] - a[1]) * dy) / length).clamp(0, 1)
      Math.hypot(point[0] - a[0] - t * dx, point[1] - a[1] - t * dy)
    end

    def middle(a, b) = [ (a[0] + b[0]) / 2, (a[1] + b[1]) / 2 ]

    def format(point) = point.map { |value| value.round(1).to_s.delete_suffix(".0") }.join(" ")
  end
end
