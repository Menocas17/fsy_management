class EventAgenda
  STAFF_MEETING = "Reunión de coordinadores, coordinadores auxiliares y consejeros".freeze
  NIGHT_MEETING = "Tiempo para meditar / Reunión de coordinadores y coordinadores auxiliares".freeze
  BOOK_OF_MORMON = "Estudio de El Libro de Mormón".freeze
  DANCE_REHEARSALS = "Clases de baile / Ensayo del programa musical / Ensayo del espectáculo de variedades".freeze
  MORNING_DEVOTIONAL = "Devocional matutino con el matrimonio director de sesión".freeze

  COMPANY_SPOT = "Punto de reunión de la compañía".freeze
  HALL = "Salón general".freeze
  DINING = "Comedor".freeze
  ROOMS = "Área de dormitorios".freeze

  DAYS = [
    [ [ "12:00", "13:30", "Almuerzo", :comida, DINING ],
      [ "14:00", "15:00", "Distribución de áreas para dormir", :actividad, ROOMS ],
      [ "15:10", "16:00", "Recorrido por las instalaciones y el recinto", :actividad, nil ],
      [ "16:10", "16:40", "Orientación para consejeros", :especial, HALL ],
      [ "16:40", "17:20", "Sesión de grupo de auxiliares y consejeros / Reunión del matrimonio director con los coordinadores", :actividad, nil ],
      [ "17:30", "18:50", "Cena", :comida, DINING ],
      [ "19:00", "20:00", "Devocional del matrimonio director de sesión", :devocional, HALL ],
      [ "20:05", "20:50", "Entrevistas y planificación con los consejeros", :actividad, nil ],
      [ "21:00", "21:30", "Lectura de El Libro de Mormón", :devocional, ROOMS ] ],
    [ [ "06:00", "07:00", "Desayuno", :comida, DINING ],
      [ "07:10", "07:50", STAFF_MEETING, :actividad, nil ],
      [ "08:00", "11:15", "Recibir a los participantes y distribución de habitaciones", :especial, nil ],
      [ "11:30", "12:50", "Almuerzo / Ensayo del programa musical", :comida, DINING ],
      [ "13:00", "13:50", "Reúnete con tu consejero", :actividad, COMPANY_SPOT ],
      [ "14:00", "14:35", "Reúnete con tu compañía", :actividad, COMPANY_SPOT ],
      [ "14:35", "14:45", "Nombre y verso cantado de la compañía", :actividad, COMPANY_SPOT ],
      [ "15:00", "16:00", "Orientación", :especial, HALL ],
      [ "16:00", "16:45", "Noche de hogar", :devocional, HALL ],
      [ "17:00", "17:50", "Juegos de la noche de hogar", :actividad, nil ],
      [ "18:05", "19:25", "Cena", :comida, DINING ],
      [ "19:40", "20:10", "Establecimiento de metas", :clase, ROOMS ],
      [ "20:10", "20:55", NIGHT_MEETING, :actividad, ROOMS ],
      [ "20:55", "21:25", "Reflexiona y repasa", :devocional, ROOMS ],
      [ "21:30", "22:30", "Lectura de El Libro de Mormón", :devocional, ROOMS ] ],
    [ [ "05:00", "05:45", STAFF_MEETING, :actividad, nil ],
      [ "05:45", "06:00", "Devocional matutino del participante", :devocional, COMPANY_SPOT ],
      [ "06:00", "07:45", "Desayuno / Limpieza personal", :comida, DINING ],
      [ "08:00", "08:50", "Estudio del Evangelio", :clase, COMPANY_SPOT ],
      [ "09:00", "10:00", MORNING_DEVOTIONAL, :devocional, HALL ],
      [ "10:05", "11:00", "Vivir el Evangelio", :clase, nil ],
      [ "11:00", "11:45", "Amar, compartir e invitar", :clase, nil ],
      [ "12:00", "13:20", "Almuerzo / Ensayo del programa musical", :comida, DINING ],
      [ "13:30", "14:30", "Clase", :clase, nil ],
      [ "14:30", "15:00", "Estandarte personal", :actividad, nil ],
      [ "15:15", "16:00", "Preparación del estandarte y versos cantados", :actividad, COMPANY_SPOT ],
      [ "16:00", "16:15", "Pautas para los bailes FSY", :clase, COMPANY_SPOT ],
      [ "16:30", "17:15", DANCE_REHEARSALS, :actividad, nil ],
      [ "17:30", "18:50", "Cena", :comida, DINING ],
      [ "19:00", "20:15", "Fiesta FSY", :especial, nil ],
      [ "20:30", "21:15", NIGHT_MEETING, :actividad, ROOMS ],
      [ "21:15", "21:45", "Reflexiona y repasa", :devocional, ROOMS ],
      [ "21:50", "22:30", BOOK_OF_MORMON, :devocional, ROOMS ] ],
    [ [ "04:40", "05:30", STAFF_MEETING, :actividad, nil ],
      [ "05:45", "06:00", "Devocional matutino del participante", :devocional, COMPANY_SPOT ],
      [ "06:00", "07:45", "Desayuno / Limpieza personal", :comida, DINING ],
      [ "08:00", "08:50", "Estudio del Evangelio", :clase, COMPANY_SPOT ],
      [ "09:00", "10:00", MORNING_DEVOTIONAL, :devocional, HALL ],
      [ "10:00", "10:20", "Distribución para la actividad deportiva", :actividad, nil ],
      [ "10:20", "12:00", "Actividad deportiva", :actividad, nil ],
      [ "12:00", "14:00", "Aseo personal / Almuerzo / Ensayo del programa musical / Preparación de versos cantados", :comida, DINING ],
      [ "14:10", "15:00", "Clase / Reunión de coordinadores y coordinadores auxiliares", :clase, nil ],
      [ "15:10", "16:10", DANCE_REHEARSALS, :actividad, nil ],
      [ "16:25", "18:10", "Noche de juegos, estandartes y versos cantados", :actividad, nil ],
      [ "18:25", "19:45", "Cena favorita y karaoke", :comida, DINING ],
      [ "19:55", "20:40", NIGHT_MEETING, :actividad, ROOMS ],
      [ "20:40", "21:10", "Reflexiona y repasa", :devocional, ROOMS ],
      [ "21:15", "22:30", BOOK_OF_MORMON, :devocional, ROOMS ] ],
    [ [ "05:00", "05:45", STAFF_MEETING, :actividad, nil ],
      [ "05:45", "06:00", "Devocional matutino del participante", :devocional, COMPANY_SPOT ],
      [ "06:00", "07:45", "Desayuno / Limpieza personal", :comida, DINING ],
      [ "08:00", "08:50", "Estudio del Evangelio", :clase, COMPANY_SPOT ],
      [ "09:00", "10:00", MORNING_DEVOTIONAL, :devocional, HALL ],
      [ "10:10", "11:40", "Actividad de Hombres y Mujeres Jóvenes", :clase, nil ],
      [ "12:00", "13:20", "Almuerzo / Ensayo del programa musical", :comida, DINING ],
      [ "13:30", "14:30", "Clase", :clase, nil ],
      [ "14:40", "15:40", "Clase", :clase, nil ],
      [ "15:55", "16:10", "Análisis sobre la reverencia y el testimonio", :clase, COMPANY_SPOT ],
      [ "16:10", "17:20", "Tiempo libre o juegos", :actividad, nil ],
      [ "17:30", "18:50", "Cena", :comida, DINING ],
      [ "19:00", "20:20", "Programa musical y devocional con la autoridad visitante", :especial, HALL ],
      [ "20:40", "21:30", "Reunión de testimonios", :especial, nil ],
      [ "22:00", "22:30", "Reflexiona y repasa / Noche de compromisos", :devocional, ROOMS ],
      [ "22:30", "23:00", NIGHT_MEETING, :actividad, ROOMS ],
      [ "23:00", "23:30", BOOK_OF_MORMON, :devocional, ROOMS ] ],
    [ [ "05:00", "05:45", STAFF_MEETING, :actividad, nil ],
      [ "05:45", "06:00", "Devocional matutino del participante", :devocional, COMPANY_SPOT ],
      [ "06:00", "07:45", "Desayuno / Limpieza personal", :comida, DINING ],
      [ "07:55", "08:45", "Estudio del Evangelio", :clase, COMPANY_SPOT ],
      [ "08:45", "09:15", "Repaso del establecimiento de metas", :clase, COMPANY_SPOT ],
      [ "09:30", "10:20", MORNING_DEVOTIONAL, :devocional, HALL ],
      [ "10:40", "11:40", "Actividad de la guía Para la Fortaleza de la Juventud", :clase, nil ],
      [ "11:55", "13:15", "Almuerzo / Ensayo del espectáculo de variedades", :comida, DINING ],
      [ "13:30", "14:45", "Espectáculo de variedades", :especial, HALL ],
      [ "14:45", "16:30", "Cambio de ropa", :actividad, ROOMS ],
      [ "16:30", "17:30", "Foto por compañía", :actividad, nil ],
      [ "17:30", "18:50", "Cena", :comida, DINING ],
      [ "18:50", "20:50", "Fiesta", :especial, nil ],
      [ "20:50", "21:00", "Llamado a la reverencia", :devocional, nil ],
      [ "21:00", "21:30", "Mensaje «Llévatelo a casa»", :especial, HALL ],
      [ "21:40", "22:10", "Mensaje «Llévatelo a casa» de la compañía", :devocional, COMPANY_SPOT ],
      [ "22:30", "23:00", BOOK_OF_MORMON, :devocional, ROOMS ] ]
  ].freeze

  STAFF_ONLY = [ STAFF_MEETING ].freeze
  STAFF_ROLES = %w[director coordinador auxiliar consejero consejero_asistente].freeze

  BEFORE_JOVENES_ARRIVE = [ "Desayuno" ].freeze

  LIGHTS_OUT = [ "Lectura de El Libro de Mormón", BOOK_OF_MORMON ].freeze

  NOTES = {
    "Almuerzo" => {
      description: "Responsable: coordinador de alimentos."
    },
    "Distribución de áreas para dormir" => {
      description: "Responsable: coordinador auxiliar.",
      counselors_notes: "Sigan las instrucciones de su coordinador auxiliar. Cada uno es responsable de sus pertenencias."
    },
    "Recorrido por las instalaciones y el recinto" => {
      description: "Responsable: coordinador de logística. Todo el personal conoce dónde serán las actividades para saber a dónde llevar a los jóvenes.",
      counselors_notes: "Sigan las indicaciones de su coordinador auxiliar y fíjense en las salidas de emergencia."
    },
    "Orientación para consejeros" => {
      description: "Responsable: coordinador. La función y las responsabilidades del consejero en la conferencia.",
      counselors_notes: "Sean puntuales y lleven su cuaderno para tomar notas."
    },
    "Sesión de grupo de auxiliares y consejeros / Reunión del matrimonio director con los coordinadores" => {
      description: "Responsable: coordinadores auxiliares y coordinador. Cada auxiliar se reúne con sus consejeros mientras el matrimonio director de sesión se reúne con los coordinadores.",
      counselors_notes: "Lleven estudiadas las actividades de cada día y sus dudas escritas para resolverlas en grupo."
    },
    "Devocional del matrimonio director de sesión" => {
      description: "Responsable: matrimonio director de sesión. Reunión obligatoria para todo el personal, en preparación para la sesión.",
      counselors_notes: "Ropa de domingo, puntualidad y cuaderno para tomar notas."
    },
    "Entrevistas y planificación con los consejeros" => {
      description: "Responsable: consejeros.",
      counselors_notes: "Conozcan a su consejero adjunto, intercambien teléfonos, reciban las asignaciones de la compañía, ubiquen su punto de reunión y fijen metas para la semana."
    },
    "Desayuno" => {
      description: "Responsable: coordinador de alimentos.",
      counselors_notes: "Buen momento para comer con tu compañero y ultimar los detalles del día."
    },
    "Desayuno / Limpieza personal" => {
      description: "Responsable: consejeros y coordinador de alimentos.",
      counselors_notes: "Ayuden a los jóvenes a comportarse bien y a quedarse en las zonas autorizadas; enséñenles a dejar limpio al terminar. Sigan el horario de duchas y desayuno de su compañía y, mientras puedan, coman con ellos.",
      logistics_notes: "Comedor listo con el horario de cada compañía."
    },
    "Almuerzo / Ensayo del programa musical" => {
      description: "Responsable: coordinador de alimentos y consejeros. Los del programa musical ensayan en este tiempo.",
      counselors_notes: "Siéntense con su compañía y hagan el recuento de los jóvenes durante el almuerzo."
    },
    "Cena" => {
      description: "Responsable: coordinador de alimentos y consejeros.",
      counselors_notes: "Comer juntos es la mejor ocasión para conocer a los jóvenes. Ayuden a que se porten bien y no salgan de las zonas autorizadas."
    },
    STAFF_MEETING => {
      description: "Responsable: coordinadores. Anuncios y cambios del día, y cómo se llevarán a cabo las actividades.",
      counselors_notes: "Lleven su horario, lápiz y manual de líder, y anoten los anuncios y los cambios de horario."
    },
    "Recibir a los participantes y distribución de habitaciones" => {
      description: "Responsable: coordinadores y coordinadores auxiliares.",
      counselors_notes: "Den la bienvenida a cada joven con una primera impresión cordial y llévenlo a su habitación. Estén alerta y dispuestos a servir durante todo el registro.",
      logistics_notes: "Mesas de registro, gafetes y la lista de habitaciones listos antes de las 8:00.",
      youth_notes: "Trae tu autorización firmada."
    },
    "Reúnete con tu consejero" => {
      description: "Responsable: consejeros y coordinadores auxiliares. El primer encuentro de cada joven con su consejero.",
      counselors_notes: "Conozcan a los jóvenes, fijen las expectativas de la semana y asignen a quién le toca cada devocional matutino del participante."
    },
    "Reúnete con tu compañía" => {
      description: "Responsable: consejeros.",
      counselors_notes: "Creen un ambiente de unidad y cariño mientras los jóvenes se conocen."
    },
    "Nombre y verso cantado de la compañía" => {
      description: "Cada compañía elige su nombre y su verso cantado."
    },
    "Orientación" => {
      description: "Responsable: coordinadores. Se presenta al matrimonio director de sesión, a los coordinadores y auxiliares, y se da la información de las actividades de la semana."
    },
    "Noche de hogar" => {
      description: "Responsable: director de sesión y coordinadores. Aquí se presenta el lema anual de los jóvenes."
    },
    "Juegos de la noche de hogar" => {
      description: "Responsable: consejeros.",
      counselors_notes: "Elijan algunos juegos del manual y, después de cada uno, tomen de cinco a diez minutos para relacionarlo con los principios del Evangelio."
    },
    "Establecimiento de metas" => {
      description: "Responsable: consejeros. Cada joven fija sus metas para la semana.",
      counselors_notes: "Den seguimiento diario a las metas personales de cada joven."
    },
    NIGHT_MEETING => {
      description: "Responsable: consejeros. Los jóvenes se preparan para dormir mientras los coordinadores y coordinadores auxiliares se reúnen.",
      counselors_notes: "Dejen que los jóvenes se relajen y conversen mientras se duchan y se preparan para acostarse; desalienten el comportamiento revoltoso."
    },
    "Reflexiona y repasa" => {
      description: "Responsable: consejeros. Cada noche los jóvenes meditan sobre lo que vivieron en el día.",
      counselors_notes: "Sigan con el atuendo de la conferencia durante Reflexiona y repasa."
    },
    "Reflexiona y repasa / Noche de compromisos" => {
      description: "Responsable: consejeros. Los jóvenes meditan sobre el día y hacen sus compromisos.",
      counselors_notes: "Sigan con el atuendo de la conferencia."
    },
    "Lectura de El Libro de Mormón" => {
      description: "Cada uno lee en su habitación."
    },
    BOOK_OF_MORMON => {
      description: "Cada joven estudia en su habitación."
    },
    "Devocional matutino del participante" => {
      description: "Responsable: consejeros y participantes. Un joven de la compañía enseña un devocional breve.",
      counselors_notes: "Asignen los devocionales de toda la semana en «Reúnete con tu consejero».",
      youth_notes: "Si te toca, prepara un mensaje corto para tu compañía."
    },
    "Estudio del Evangelio" => {
      description: "Responsable: consejeros. En el punto de reunión de la compañía, para crecer en el amor por las Escrituras y el hábito del estudio diario."
    },
    MORNING_DEVOTIONAL => {
      description: "Responsable: coordinador y matrimonio director de sesión.",
      counselors_notes: "Si invitaron a jóvenes de su compañía a orar o a un número musical, que entren primero al salón."
    },
    "Vivir el Evangelio" => {
      description: "Responsable: matrimonio director de sesión, coordinadores y coordinadores auxiliares.",
      counselors_notes: "El lunes pregunten quién trajo recuerdos, historias, fotos o la tarjeta del templo de un antepasado para compartir.",
      youth_notes: "Trae algo de un antepasado tuyo (una historia, una foto) si lo tienes."
    },
    "Amar, compartir e invitar" => {
      description: "Responsable: consejeros y coordinadores auxiliares. Basada en el devocional «Juventud de Israel» del presidente Russell M. Nelson."
    },
    "Clase" => {
      description: "Responsable: coordinador auxiliar y maestros del SEI.",
      counselors_notes: "Si invitaron a jóvenes de su compañía a participar, que entren primero al salón."
    },
    "Clase / Reunión de coordinadores y coordinadores auxiliares" => {
      description: "Responsable: coordinador auxiliar. Mientras los jóvenes están en clase, los coordinadores y auxiliares se reúnen."
    },
    "Estandarte personal" => {
      description: "Responsable: coordinador auxiliar.",
      counselors_notes: "Repartan la hoja de «Estandarte personal» y quédense con los jóvenes para resolver dudas y darles ideas."
    },
    "Preparación del estandarte y versos cantados" => {
      description: "Responsable: consejeros y participantes. Cada compañía prepara su estandarte y sus versos cantados para la competencia.",
      counselors_notes: "Reciben el estandarte y los materiales en la reunión con su coordinador auxiliar."
    },
    "Pautas para los bailes FSY" => {
      description: "Responsable: consejeros. Cómo se baila en FSY y el protocolo para invitar a bailar."
    },
    DANCE_REHEARSALS => {
      description: "Responsable: coordinador auxiliar.",
      counselors_notes: "Sigan las instrucciones de su coordinador auxiliar y participen en lo que les asignen."
    },
    "Fiesta FSY" => {
      description: "Responsable: todos.",
      counselors_notes: "Hagan cumplir las normas del baile, bailen con los jóvenes y estén pendientes de quien no está siendo invitado.",
      youth_notes: "Ropa modesta y zapatos cómodos."
    },
    "Distribución para la actividad deportiva" => {
      description: "Cada compañía va a la cancha de su estaca."
    },
    "Actividad deportiva" => {
      description: "Responsable: todos.",
      counselors_notes: "Quédense con los jóvenes de la estaca asignada en todo momento y acompañen a los que jueguen hasta su cancha.",
      logistics_notes: "Canchas e implementos deportivos revisados un día antes; agua en cada cancha.",
      youth_notes: "Ropa deportiva, tenis, gorra y bloqueador."
    },
    "Aseo personal / Almuerzo / Ensayo del programa musical / Preparación de versos cantados" => {
      description: "Responsable: consejeros y coordinador de alimentos."
    },
    "Noche de juegos, estandartes y versos cantados" => {
      description: "Responsable: coordinadores auxiliares.",
      counselors_notes: "Prepárense para enseñar los juegos: pasen al frente a un par de jóvenes, muestren cómo se juega y respondan las preguntas."
    },
    "Cena favorita y karaoke" => {
      description: "Responsable: coordinador de música.",
      counselors_notes: "Siéntense con su compañía y canten con ellos."
    },
    "Actividad de Hombres y Mujeres Jóvenes" => {
      description: "«El Libro de Mormón: Otro testamento de Jesucristo». Responsable: consejeros.",
      counselors_notes: "Guíen a los jóvenes en la actividad del Manual para el participante y analicen los testigos espirituales y físicos del Libro de Mormón."
    },
    "Análisis sobre la reverencia y el testimonio" => {
      description: "Responsable: consejeros. En el punto de reunión de la compañía: un himno y Doctrina y Convenios 88:67–68.",
      counselors_notes: "Enseñen que la reverencia no es solo estar callado, sino una condición del ser."
    },
    "Programa musical y devocional con la autoridad visitante" => {
      description: "Responsable: la autoridad visitante.",
      counselors_notes: "Que los jóvenes entren con reverencia y con sus notas a la mano para escribir lo que sientan."
    },
    "Reunión de testimonios" => {
      description: "Responsable: coordinador auxiliar.",
      counselors_notes: "Comprueben que la compañía esté completa antes de ir. Animen a los jóvenes a compartir o escribir su testimonio y a permanecer reverentes.",
      youth_notes: "Ven preparado para compartir lo que aprendiste esta semana."
    },
    "Repaso del establecimiento de metas" => {
      description: "Responsable: consejeros. Los jóvenes repasan las metas que se pusieron el lunes."
    },
    "Actividad de la guía Para la Fortaleza de la Juventud" => {
      description: "Responsable: coordinador auxiliar y consejeros. Un auxiliar la presenta y los consejeros dirigen el juego y el análisis en grupo."
    },
    "Espectáculo de variedades" => {
      description: "Responsable: coordinador del espectáculo de variedades y coordinador auxiliar.",
      counselors_notes: "Quédense con su compañía y anímenla a apoyar a los jóvenes que presentan su talento.",
      logistics_notes: "Sonido, micrófonos y la lista de números listos antes de empezar."
    },
    "Mensaje «Llévatelo a casa»" => {
      description: "Responsable: matrimonio director de sesión.",
      counselors_notes: "Siéntense con los jóvenes y anímenlos a tomar notas; después les ayudarán a crear sus metas de «Llévatelo a casa»."
    },
    "Mensaje «Llévatelo a casa» de la compañía" => {
      description: "Cada compañía repasa la «Invitación a hacer y llegar a ser» y escribe sus metas para casa.",
      counselors_notes: "Esta noche hay guardia nocturna: cada consejero en su salida, escalera o edificio asignado hasta que su área esté en silencio."
    }
  }.freeze

  PREPARATION = {
    "Devocional del matrimonio director de sesión" => [ "Ropa de domingo y cuaderno para tomar notas" ],
    STAFF_MEETING => [ "Llevar el horario, un lápiz y el manual de líderes" ],
    "Reúnete con tu consejero" => [ "Decidir qué joven da cada devocional matutino", "Acordar las expectativas de la semana" ],
    "Juegos de la noche de hogar" => [ "Elegir los juegos del manual", "Pensar qué principio del Evangelio enseña cada juego" ],
    "Devocional matutino del participante" => [ "Recordarle su mensaje al joven que le toca" ],
    MORNING_DEVOTIONAL => [ "Avisar a los jóvenes invitados a orar o cantar que entran primero" ],
    "Vivir el Evangelio" => [ "Preguntar quién trajo un recuerdo o una historia de un antepasado" ],
    "Estandarte personal" => [ "Tener las hojas de «Estandarte personal»" ],
    "Preparación del estandarte y versos cantados" => [ "Recoger el estandarte y los materiales con el coordinador auxiliar" ],
    "Fiesta FSY" => [ "Recordar a los jóvenes: ropa modesta y zapatos cómodos" ],
    "Actividad deportiva" => [ "Saber a qué cancha va la estaca asignada", "Recordar a los jóvenes: ropa deportiva, gorra y bloqueador" ],
    "Noche de juegos, estandartes y versos cantados" => [ "Repasar los juegos y elegir quién ayuda a mostrarlos" ],
    "Actividad de Hombres y Mujeres Jóvenes" => [ "Repasar la actividad del Manual para el participante" ],
    "Análisis sobre la reverencia y el testimonio" => [ "Elegir el himno y leer Doctrina y Convenios 88:67–68" ]
  }.freeze

  COMPANY_LEADS = {
    "joven" => [ "Devocional matutino del participante" ],
    "consejeros" => [
      "Reúnete con tu consejero", "Reúnete con tu compañía", "Nombre y verso cantado de la compañía", "Juegos de la noche de hogar",
      "Establecimiento de metas", "Estudio del Evangelio", "Amar, compartir e invitar", "Preparación del estandarte y versos cantados",
      "Pautas para los bailes FSY", "Actividad de Hombres y Mujeres Jóvenes", "Análisis sobre la reverencia y el testimonio",
      "Repaso del establecimiento de metas", "Actividad de la guía Para la Fortaleza de la Juventud", "Mensaje «Llévatelo a casa» de la compañía"
    ]
  }.freeze

  HEADCOUNTS = [
    "Almuerzo / Ensayo del programa musical", "Almuerzo / Ensayo del espectáculo de variedades",
    "Aseo personal / Almuerzo / Ensayo del programa musical / Preparación de versos cantados", "Reunión de testimonios"
  ].freeze

  HOSTED = %i[devocional especial].freeze

  def self.load_preparation
    Activity.where(title: PREPARATION.keys).where.missing(:tasks).to_a.each do |activity|
      PREPARATION.fetch(activity.title).each_with_index { |text, position| activity.tasks.create!(text: text, position: position) }
    end.size
  end

  def self.load_company_leads
    COMPANY_LEADS.sum { |lead, titles| Activity.company_lead_nadie.where(title: titles).update_all(company_lead: lead, updated_at: Time.current) }
  end

  def self.load_headcounts
    Activity.where(title: HEADCOUNTS, headcount: false).update_all(headcount: true, updated_at: Time.current)
  end

  def initialize(hosts: [])
    @hosts = hosts.compact
  end

  def create
    Activity.transaction do
      Activity.destroy_all
      Activity.event_days.first(DAYS.size).zip(DAYS).each do |day, slots|
        slots.each { |slot| activity(day, *slot) }
      end
    end
    Activity.count
  end

  private
    def activity(day, start_time, end_time, title, category, location)
      notes = NOTES.fetch(title, {})
      notes = notes.merge(description: [ notes[:description], "Se apagan las luces a las #{end_time}." ].compact.join(" ")) if LIGHTS_OUT.include?(title)
      audience = STAFF_ONLY.include?(title) ? { audience: :por_roles, target_roles: STAFF_ROLES } : {}
      record = Activity.create!(title: title, category: category, location: location, date: day.to_s,
                                start_time: start_time, end_time: end_time,
                                task_lines: PREPARATION.fetch(title, []).join("\n"),
                                company_lead: COMPANY_LEADS.keys.find { |lead| COMPANY_LEADS[lead].include?(title) } || "nadie",
                                staff_only_meal: BEFORE_JOVENES_ARRIVE.include?(title),
                                headcount: HEADCOUNTS.include?(title), **notes, **audience)
      record.responsibles << @hosts if HOSTED.include?(category)
      record
    end
end
