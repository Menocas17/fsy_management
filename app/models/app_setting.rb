# Ajustes del sistema como pares clave/valor, para lo que no pertenece a ningún registro.
class AppSetting < ApplicationRecord
  validates :key, presence: true, uniqueness: true

  # Una página lee varios interruptores: la tabla entera se carga una vez por request (o job) y se olvida al escribir.
  after_save :forget_values
  after_destroy :forget_values

  def self.[](key)
    values[key.to_s]
  end

  def self.[]=(key, value)
    find_or_initialize_by(key: key.to_s).update!(value: value)
  end

  def self.values
    Current.app_settings ||= pluck(:key, :value).to_h
  end

  def self.forget_values
    Current.app_settings = nil
  end

  private
    def forget_values
      self.class.forget_values
    end
end
