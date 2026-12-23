# Redibuja el fondo del plano del hotel (las capas de config/hotel_las_mercedes_map.json) con formas limpias, leídas
# del PDF «Mapa Hotel LasMercedes» (una imagen, sin vectores): rectángulos para los edificios, arcos exactos para los
# andenes y rectas para lo demás. El hotel está trazado en círculos concéntricos —los tres arcos de las alas A, los
# pasillos de B y C2 y las líneas entre columnas de cuartos comparten CENTER—, así que los arcos se miden una vez
# (radio y dónde empiezan y terminan) en vez de copiar el contorno pixel a pixel.
#
# Las medidas están en píxeles de la página del PDF a 2000 px de ancho (pdftoppm -r 150); PLAN las pasa a las
# unidades del plano, las mismas de los cuartos. Los cuartos, bloques, referencias y pasillos del JSON no se tocan.
#
#   bundle exec ruby script/hotel_map_layers.rb            # escribe las capas en el JSON
#   bundle exec ruby script/hotel_map_layers.rb --image    # además, devuelve un SVG en coordenadas de la imagen,
#                                                          # para superponerlo al PDF y comprobar que calza
require "json"

FILE = File.expand_path("../config/hotel_las_mercedes_map.json", __dir__)

SCALE = 1.2766
OFFSET = [ -216.8, -16.9 ].freeze
CENTER = [ 923.4, 873.0 ].freeze

IMAGE = ARGV.include?("--image")

def plan(x, y)
  return [ x, y ] if IMAGE

  [ x * SCALE + OFFSET[0], y * SCALE + OFFSET[1] ]
end

def len(value) = IMAGE ? value : value * SCALE
def num(value) = value.round(1).to_s.delete_suffix(".0")
def pt(x, y) = plan(x, y).map { |value| num(value) }.join(" ")

def poly(*points) = "M#{points.map { |x, y| pt(x, y) }.join("L")}Z"
def rect(x0, y0, x1, y1) = poly([ x0, y0 ], [ x1, y0 ], [ x1, y1 ], [ x0, y1 ])
def line(*points) = "M#{points.map { |x, y| pt(x, y) }.join("L")}"

def round_rect(x0, y0, x1, y1, radius)
  r = len(radius)
  (ax, ay), (bx, by) = plan(x0, y0), plan(x1, y1)
  "M#{num(ax + r)} #{num(ay)}H#{num(bx - r)}A#{num(r)} #{num(r)} 0 0 1 #{num(bx)} #{num(ay + r)}" \
    "V#{num(by - r)}A#{num(r)} #{num(r)} 0 0 1 #{num(bx - r)} #{num(by)}H#{num(ax + r)}" \
    "A#{num(r)} #{num(r)} 0 0 1 #{num(ax)} #{num(by - r)}V#{num(ay + r)}A#{num(r)} #{num(r)} 0 0 1 #{num(ax + r)} #{num(ay)}Z"
end

def circle(x, y, radius)
  r = len(radius)
  cx, cy = plan(x, y)
  "M#{num(cx - r)} #{num(cy)}A#{num(r)} #{num(r)} 0 1 0 #{num(cx + r)} #{num(cy)}A#{num(r)} #{num(r)} 0 1 0 #{num(cx - r)} #{num(cy)}Z"
end

def ellipse(x, y, rx, ry)
  a, b = len(rx), len(ry)
  cx, cy = plan(x, y)
  "M#{num(cx - a)} #{num(cy)}A#{num(a)} #{num(b)} 0 1 0 #{num(cx + a)} #{num(cy)}A#{num(a)} #{num(b)} 0 1 0 #{num(cx - a)} #{num(cy)}Z"
end

# El punto de la mitad de arriba del círculo de radio r que cae en x.
def on_ring(radius, x) = [ x, CENTER[1] - Math.sqrt(radius**2 - (x - CENTER[0])**2) ]

def polar(radius, degrees)
  angle = degrees * Math::PI / 180
  [ CENTER[0] + radius * Math.cos(angle), CENTER[1] + radius * Math.sin(angle) ]
end

# Un andén en arco sobre el círculo de radio r, de la x de la izquierda a la de la derecha.
def ring(radius, from_x, to_x)
  r = num(len(radius))
  "M#{pt(*on_ring(radius, from_x))}A#{r} #{r} 0 0 1 #{pt(*on_ring(radius, to_x))}"
end

def spoke(degrees, from_r, to_r) = line(polar(from_r, degrees), polar(to_r, degrees))

# Un rectángulo girado: dos lados paralelos a la recta a→b, de la distancia t0 a t1 sobre ella y de o0 a o1
# hacia su izquierda (en pantalla, con y hacia abajo).
def along(a, b, t0, t1, o0, o1)
  dx, dy = b[0] - a[0], b[1] - a[1]
  length = Math.hypot(dx, dy)
  ux, uy = dx / length, dy / length
  nx, ny = uy, -ux
  corner = ->(t, o) { [ a[0] + ux * t + nx * o, a[1] + uy * t + ny * o ] }
  poly(corner.(t0, o0), corner.(t1, o0), corner.(t1, o1), corner.(t0, o1))
end

C3 = [ [ 567, 432 ], [ 685, 356 ] ].freeze

layers = {
  # Jardines: la franja de arriba, que baja por la derecha.
  "garden" => [
    "M#{pt(172, 15)}L#{pt(1376, 15)}L#{pt(1376, 734)}L#{pt(1312, 734)}L#{pt(1312, 265)}" \
    "C#{pt(1240, 215)} #{pt(1120, 175)} #{pt(1040, 161)}L#{pt(1027, 100)}L#{pt(514, 100)}L#{pt(482, 130)}L#{pt(172, 130)}Z"
  ],
  # Canchas y las terrazas de las piscinas.
  "deck" => [
    rect(258, 15, 402, 73),
    rect(235, 160, 305, 265),
    poly([ 388, 458 ], [ 484, 458 ], [ 550, 511 ], [ 536, 622 ], [ 388, 622 ]),
    circle(706, 332, 40)
  ],
  # El agua.
  "water" => [
    poly([ 427, 528 ], [ 490, 502 ], [ 520, 536 ], [ 504, 558 ], [ 488, 546 ], [ 436, 568 ]),
    ellipse(706, 333, 23, 14)
  ],
  # Las zonas verdes de verdad: el parqueo, la de emergencia junto a D5, los jardines de la calle.
  "green" => [
    rect(852, 135, 978, 150), rect(852, 150, 868, 158), rect(962, 150, 978, 158),
    rect(842, 202, 988, 217), rect(842, 217, 858, 226), rect(972, 217, 988, 226),
    circle(394, 567, 24),
    "M#{pt(376, 814)}L#{pt(614, 814)}L#{pt(614, 756)}L#{pt(662, 756)}L#{pt(618, 845)}Q#{pt(610, 862)} #{pt(592, 862)}" \
    "L#{pt(386, 862)}Q#{pt(376, 862)} #{pt(376, 852)}Z",
    "M#{pt(645, 829)}L#{pt(890, 829)}Q#{pt(912, 829)} #{pt(912, 850)}L#{pt(912, 861)}L#{pt(645, 861)}Z",
    "M#{pt(1011, 829)}L#{pt(954, 829)}Q#{pt(932, 829)} #{pt(932, 850)}L#{pt(932, 861)}L#{pt(1011, 861)}Z",
    round_rect(865, 779, 984, 791, 6)
  ],
  # Los edificios.
  "navy" => [
    rect(358, 383, 483, 452), rect(483, 410, 530, 434),                         # Salón Nicaragua y su paso
    poly([ 511, 456 ], [ 536, 435 ], [ 579, 479 ], [ 554, 503 ]),               # Pool bar
    rect(300, 554, 338, 581),                                                    # Salón Güegüense
    poly([ 271, 625 ], [ 348, 592 ], [ 360, 629 ], [ 290, 663 ]),               # Salón América
    rect(357, 671, 394, 685),
    rect(394, 630, 587, 692),                                                    # Salón Las Mercedes
    rect(375, 693, 614, 814), rect(614, 730, 663, 756),                         # Restaurante, cocina, comedor, bodega
    rect(620, 697, 1065, 720),                                                   # El corredor del lobby
    rect(835, 652, 1015, 720), rect(907, 720, 941, 778),                        # Lobby y su entrada
    rect(899, 571, 949, 608),                                                    # Salón Ometepe
    poly([ 1065, 697 ], [ 1132, 697 ], [ 1132, 661 ], [ 1240, 661 ], [ 1240, 465 ], [ 1312, 465 ],
         [ 1312, 734 ], [ 1132, 734 ], [ 1132, 778 ], [ 1065, 778 ]),         # Seguridad y administración
    rect(293, 764, 370, 853),                                                    # La Casona
    along(*C3, 40, 128, 8, 30),                                                  # Bodega A&B y baños
    along(*C3, 38, 122, -8, -28)                                                 # Sala de masaje y gimnasio
  ],
  "brown" => [ rect(1067, 15, 1200, 62) ],                                      # Lavandería
  "amber" => [ rect(245, 297, 292, 343) ]                                       # Capilla
}

# Los andenes: líneas de ancho fijo, que la vista dibuja con trazo.
walks = [
  # Los tres arcos de las alas A, el que baja a la piscina y el que sube a la piscina pequeña.
  { "d" => ring(511.6, 548, 1218), "width" => len(17) },
  { "d" => "#{line([ 593, 470 ], [ 593, 636 ])}C#{pt(593, 650)} #{pt(615, 628)} #{pt(*on_ring(379.5, 655))}" \
           "A#{num(len(379.5))} #{num(len(379.5))} 0 0 1 #{pt(*on_ring(379.5, 1176))}", "width" => len(17) },
  { "d" => ring(245, 745, 1102), "width" => len(17) },
  { "d" => line([ 719, 368 ], [ 723, 400 ]), "width" => len(11) },
  # Ala B: el que baja y sus dos pasillos en arco.
  { "d" => line([ 1040, 196 ], [ 1003, 366 ]), "width" => len(11) },
  { "d" => ring(588, 1026, 1258), "width" => len(11) },
  { "d" => ring(655.5, 1037, 1275), "width" => len(11) },
  # Ala C: C1, C2 con sus pasillos en arco y C3.
  { "d" => line([ 956, 258 ], [ 956, 364 ]), "width" => len(11) },
  { "d" => line([ 797, 204 ], [ 829, 368 ]), "width" => len(11) },
  { "d" => ring(680, 718, 800), "width" => len(11) },
  { "d" => ring(615.6, 745, 807), "width" => len(10) },
  { "d" => ring(553, 757, 892), "width" => len(10) },
  { "d" => line([ 566, 505 ], [ 567, 432 ], C3[1]), "width" => len(11) },
  # Ala D.
  { "d" => line([ 415, 222 ], [ 342.5, 222 ], [ 342.5, 284.5 ], [ 634, 284.5 ]), "width" => len(11) },
  { "d" => line([ 358, 349 ], [ 496, 349 ], [ 496, 284.5 ]), "width" => len(11) },
  { "d" => line([ 517, 412 ], [ 527, 368 ], [ 584, 333 ]), "width" => len(11) },
  { "d" => line([ 349, 518 ], [ 349, 598 ], [ 356, 616 ]), "width" => len(14) },
  { "d" => line([ 352, 524 ], [ 386, 550 ]), "width" => len(10) },
  { "d" => line([ 352, 600 ], [ 386, 583 ]), "width" => len(10) }
]

# Las líneas finas: entre las columnas de cuartos de las alas A (radios del mismo centro), las de las canchas y
# la orilla de la calle.
dividers = [ -127, -114.9, -102.2, -89.9, -77.7, -65, -53 ].flat_map { |degrees| [ spoke(degrees, 256, 371), spoke(degrees, 389, 503) ] }
dividers.pop # a -53°, más allá del arco del medio, ya no hay cuartos
court = [
  line([ 289, 15 ], [ 289, 73 ]), line([ 374, 15 ], [ 374, 73 ]), line([ 258, 60 ], [ 402, 60 ]),
  line([ 235, 213 ], [ 305, 213 ]),
  "M#{pt(250, 160)}A#{num(len(20))} #{num(len(20))} 0 0 0 #{pt(290, 160)}",
  "M#{pt(250, 265)}A#{num(len(20))} #{num(len(20))} 0 0 1 #{pt(290, 265)}"
]
street = [ line([ 172, 862 ], [ 195, 862 ], [ 222, 831 ]), line([ 245, 862 ], [ 596, 862 ]), line([ 1070, 862 ], [ 1376, 862 ]) ] +
         [ 172, 280, 428, 575, 723, 872, 1020, 1168, 1318 ].map { |x| line([ x, 905 ], [ [ x + 74, 1352 ].min, 905 ]) }

lines = [
  { "kind" => "divider", "d" => dividers.join, "width" => len(4) },
  { "kind" => "court", "d" => court.join, "width" => len(1.6) },
  { "kind" => "street", "d" => street.join, "width" => len(2.4) }
]

if IMAGE
  colors = { "garden" => "#7c7", "deck" => "#ccc", "water" => "#39f", "green" => "#070", "navy" => "#f0f", "brown" => "#c60", "amber" => "#fc0" }
  body = layers.map { |layer, paths| %(<path d="#{paths.join}" fill="#{colors[layer]}" fill-opacity=".45" fill-rule="evenodd"/>) }.join
  body += walks.map { |walk| %(<path d="#{walk["d"]}" fill="none" stroke="#f00" stroke-opacity=".55" stroke-width="#{walk["width"]}"/>) }.join
  body += lines.map { |item| %(<path d="#{item["d"]}" fill="none" stroke="#0a0" stroke-width="#{item["width"]}"/>) }.join
  puts body
else
  data = JSON.parse(File.read(FILE))
  data["layers"] = layers.transform_values(&:join)
  data["walks"] = walks.map { |walk| walk.merge("width" => walk["width"].round(1)) }
  data["lines"] = lines.map { |item| item.merge("width" => item["width"].round(1)) }
  File.write(FILE, JSON.generate(data))
  puts "Capas escritas en #{FILE}"
end
