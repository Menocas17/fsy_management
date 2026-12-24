module IdentityDocument
  TYPES = { "cedula" => "Cédula", "pasaporte" => "Pasaporte", "partida" => "Partida de nacimiento" }.freeze
  CEDULA = /\A\d{13}[A-Z]\z/
  PASSPORT = /\A(?=.*\d)[A-Z0-9]{5,15}\z/
  HINTS = { "cedula" => "13 números y una letra, como viene en la cédula: 001-010203-1000A.",
            "pasaporte" => "Las letras y números del pasaporte, sin espacios.",
            "partida" => "El número de la partida con su tomo y folio, como vienen en ella." }.freeze
  PLACEHOLDERS = { "cedula" => "001-010203-1000A", "pasaporte" => "C01234567", "partida" => "Partida 123, tomo 45, folio 67" }.freeze

  module_function

  def normalize(type, number)
    type.to_s == "partida" ? number.to_s.squish.presence : number.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence
  end

  def cedula_birth_date(number)
    digits = number.to_s[3, 6]
    return unless digits&.match?(/\A\d{6}\z/)

    day, month, year = digits[0, 2].to_i, digits[2, 2].to_i, digits[4, 2].to_i
    century = year > Date.current.year % 100 ? 1900 : 2000
    Date.new(century + year, month, day)
  rescue Date::Error
    nil
  end

  def error_for(type, number, birth_date: nil)
    number = number.to_s
    case type.to_s
    when "cedula"
      return "no parece una cédula: son 13 números y una letra al final (001-010203-1000A)" unless number.match?(CEDULA)

      born = cedula_birth_date(number)
      return "no parece una cédula: los 6 números del medio son la fecha de nacimiento (día, mes y año) y «#{number[3, 6]}» no es una fecha" unless born
      "no coincide con la fecha de nacimiento: la cédula dice #{born.strftime("%d/%m/%Y")}" if birth_date && born != birth_date
    when "pasaporte"
      "no parece un pasaporte: de 5 a 15 letras y números, con al menos un número" unless number.match?(PASSPORT)
    when "partida"
      "no parece una partida de nacimiento: escribe su número, tomo y folio" unless number.length.between?(2, 80) && number.match?(/\d/)
    end
  end
end
