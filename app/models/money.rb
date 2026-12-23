module Money
  CURRENCIES = { "NIO" => "C$", "USD" => "US$" }.freeze
  CURRENCY_LABELS = { "NIO" => "Córdobas (C$)", "USD" => "Dólares (US$)" }.freeze

  module_function

  # El último punto o coma es decimal solo si le siguen uno o dos dígitos; si no, separa miles.
  def parse(text)
    cleaned = text.to_s.gsub(/[^\d.,]/, "")
    return nil unless cleaned.match?(/\d/)

    separator = cleaned.rindex(/[.,]/)
    if separator && cleaned.length - separator - 1 <= 2
      whole = cleaned[0...separator].delete(".,")
      fraction = cleaned[(separator + 1)..].ljust(2, "0")
    else
      whole = cleaned.delete(".,")
      fraction = "00"
    end
    whole.to_i * 100 + fraction.to_i
  end

  def format(cents, currency = "NIO")
    return "—" if cents.nil?

    amount = cents.abs / 100.0
    whole, fraction = Kernel.format("%.2f", amount).split(".")
    whole = whole.reverse.scan(/\d{1,3}/).join(",").reverse
    "#{"-" if cents.negative?}#{CURRENCIES.fetch(currency, currency)} #{whole}.#{fraction}"
  end

  def to_input(cents)
    cents && Kernel.format("%.2f", cents / 100.0)
  end
end
