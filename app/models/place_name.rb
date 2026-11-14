# Limpia lo que se escribe a mano (o llega en inglés del archivo de la Iglesia) para la estaca y el barrio del staff
# que viene de fuera de las estacas que participan (other_stake / other_ward), y el nombre y correo del obispo:
#
# - «Managua Nicaragua Universitaria Stake», «Estaca universitaria» y «Universitaria» quedan «Universitaria»;
#   «León Nicaragua Stake», «León»
#   (como se muestran las estacas que participan: sin «Estaca» ni «Distrito»).
# - «San Judas Ward» queda «Barrio San Judas»; «Tipitapa Branch», «Rama Tipitapa».
# - «Obispo guillermo torres» queda «Guillermo Torres».
# - Lo que solo dice que no hay dato («N/A», «nil», «ninguno», «-») queda vacío.
#
# Participant lo aplica antes de guardar; `bin/rails datos:normalizar_lugares` lo pasa por las fichas que ya están.
module PlaceName
  # Normalizadas (sin tildes, minúsculas, sin puntuación): respuestas que no son un dato.
  PLACEHOLDERS = [
    "", "na", "n a", "nil", "null", "none", "no", "ninguno", "ninguna", "no aplica", "no hay", "no se", "no lo se",
    "no tengo", "sin barrio", "sin estaca", "sin obispo", "desconocido", "x", "nan", "enti", "empty"
  ].to_set.freeze

  # Las palabras que se quedan en minúscula dentro de un nombre propio («Barrio La Máximo Jerez» la conserva al inicio).
  LOWERCASE = %w[de del la las los y e el].to_set.freeze

  # Lo que va antes del nombre del obispo y no es parte de él.
  BISHOP_TITLES = /\A(?:(?:el|la)\s+)?(?:presidente\s+de\s+rama|presidente|obispo|obpo|pdte|pte|hermano|hno|bishop|president)\b\.?\s*/i

  module_function

  def placeholder?(value)
    PLACEHOLDERS.include?(ImportRowEvaluator.normalize(value).gsub(/[^a-z0-9 ]+/, " ").squish)
  end

  def stake(value)
    text = clean(value) or return
    text = text.gsub(/\b(?:estaca|stake|distrito|district)\b/i, "").squish
    # «Managua Nicaragua Universitaria»: la ciudad y el país del nombre oficial sobran; «León Nicaragua», el país.
    text = text.sub(/\A.*?\bnicaragua\s+/i, "") if text.match?(/\bnicaragua\s+\S/i)
    text = text.sub(/\s+nicaragua\z/i, "")
    text.presence && titleize(text)
  end

  def ward(value)
    text = clean(value) or return
    kind = if text.match?(/\b(?:rama|branch)\b/i) then "Rama"
    elsif text.match?(/\b(?:barrio|ward)\b/i) then "Barrio"
    end
    text = text.gsub(/\b(?:barrio|ward|rama|branch)\b/i, "").squish
    return if text.blank? || placeholder?(text)

    [ kind, titleize(text) ].compact.join(" ")
  end

  def bishop_name(value)
    text = clean(value) or return
    text = text.sub(BISHOP_TITLES, "").squish
    text.presence && !placeholder?(text) ? titleize(text) : nil
  end

  def email(value)
    text = clean(value) or return
    text.downcase.delete(" ")
  end

  # Mayúscula al inicio de cada palabra, sin tocar las tildes; los conectores en minúscula salvo al principio.
  def titleize(text)
    text.squish.split(" ").each_with_index.map do |word, index|
      lower = word.downcase
      index.positive? && LOWERCASE.include?(lower) ? lower : lower.sub(/\A\p{L}/) { _1.upcase }
    end.join(" ")
  end

  def clean(value)
    text = value.to_s.squish
    text.presence unless placeholder?(text) || text.match?(/\A[\p{P}\s]+\z/)
  end
end
