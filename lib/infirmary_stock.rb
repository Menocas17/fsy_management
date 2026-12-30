class InfirmaryStock
  INVENTORIES = [
    { name: "Medicamentos", icon: "pill", color: "rose", infirmary: true,
      description: "Lo que enfermería da desde la ficha clínica", items: [
        [ "Enantyum bebible 25 mg", "sobres", 60, "Dolor. La lista dice 250 mg, pero su presentación es de 25 mg: confirmar en la caja." ],
        [ "Acetaminofén 500 mg", "tabletas", 150, "Dolor" ],
        [ "Ketorolac 10 mg (oral)", "tabletas", 60, "Dolor" ],
        [ "Metamizol 500 mg", "tabletas", 30, "Dolor" ],
        [ "Diclofenaco 50 mg (oral)", "tabletas", 70, "Dolor" ],
        [ "IRS", "tabletas", 80, "Sintomático" ],
        [ "Virogrip Día", "cápsulas", 150, "Sintomático. Cápsulas de gel." ],
        [ "Paracetamol / metocarbamol 350/400 mg", "tabletas", 90, "Relajante muscular. Dosis deducida: confirmar en la caja." ],
        [ "Omeprazol 20 mg", "cápsulas", 300, "Gástrico" ],
        [ "Hidróxido de magnesio", "frascos", 6, "Gástrico" ],
        [ "Loperamida 2 mg", "tabletas", 60, "Gástrico" ],
        [ "Airessa Compuesto Dual", "cápsulas", 50, "Gástrico" ],
        [ "Enzimas digestivas", "tabletas", 150, "Gástrico" ],
        [ "Dimenhidrinato 25 mg", "tabletas", 100, "Gástrico" ],
        [ "Rociverina 10 mg", "tabletas", 100, "Gástrico" ],
        [ "Ciruelax 125 mg", "cápsulas", 300, "Gástrico" ],
        [ "Lactulosa jarabe", "frascos", 10, "Gástrico" ],
        [ "Diclofenaco gel", "tubos", 20, "Crema" ],
        [ "Fisiocrem gel", "tubos", 8, "Crema" ],
        [ "Difenhidramina 25 mg (oral)", "tabletas", 100, "Alergia" ],
        [ "Rupatadina 10 mg", "tabletas", 30, "Alergia" ],
        [ "Loratadina 10 mg", "tabletas", 200, "Alergia" ],
        [ "Amoxicilina simple 500 mg", "cápsulas", 30, "Antibiótico. Dosis deducida: confirmar en la caja." ],
        [ "Suero oral (Electrolit o Pedialyte)", "botellas", 150, "Varios" ],
        [ "Suero oral en sobres", "sobres", 100, "Varios. De diferentes sabores." ],
        [ "Lidocaína 2 % (10 ml)", "frascos", 3, "Varios" ],
        [ "Solución salina 500 ml", "bolsas", 30, "Varios" ],
        [ "Zorritones", "caramelos", 80, "Varios. 4 cajas, contadas a 20 por caja." ],
        [ "Amigdocaína", "tabletas", 120, "Varios. 15 cajas de 8 tabletas." ],
        [ "Hidrocortisona 500 mg IV", "ampollas", 20, "Emergencia" ],
        [ "Ketorolac 30 mg IV", "ampollas", 50, "Emergencia" ],
        [ "Dimenhidrinato 50 mg IV", "ampollas", 60, "Emergencia" ],
        [ "Difenhidramina 25 mg IV", "ampollas", 50, "Emergencia" ],
        [ "Diclofenaco 75 mg IM", "ampollas", 90, "Emergencia" ],
        [ "Diazepam 10 mg", "ampollas", 6, "Emergencia" ],
        [ "Nifedipino 10 mg", "cápsulas", 20, "Especial. 1 caja, contada a 20 cápsulas." ],
        [ "Captopril 25 mg", "tabletas", 30, "Especial. 1 caja, contada a 30 tabletas." ],
        [ "Migradorixina", "tabletas", 30, "Especial" ],
        [ "Bromuro de ipratropio para nebulizar", "frascos", 1, "Especial" ],
        [ "Salbutamol para nebulizar", "frascos", 1, "Especial" ],
        [ "Inhalador de salbutamol", "u", 3, "Especial" ],
        [ "Inhalador de budesonida", "u", 3, "Especial" ]
      ] },
    { name: "Material de enfermería", icon: "bandage", color: "pink", infirmary: true,
      description: "Curación, jeringas y lo que se gasta al atender", items: [
        [ "Jeringas de 2 ml (insulina)", "u", 20 ],
        [ "Jeringas de 10 ml", "u", 80 ],
        [ "Nylon 2-0", "u", 3 ],
        [ "Nylon 3-0", "u", 3 ],
        [ "Nylon 4-0", "u", 3 ],
        [ "Clorhexidina", "frascos", 3 ],
        [ "Gasas estériles de rollo", "rollos", 20 ],
        [ "Guantes de látex sin polvo talla S", "cajas", 3 ],
        [ "Micropore", "rollos", 4 ],
        [ "Curitas", "cajas", 4 ],
        [ "Pañales para adultos", "bolsas", 2 ],
        [ "Algodón", "rollos", 12 ],
        [ "Alcohol 80 % (1 litro)", "botellas", 7 ],
        [ "Guatas 6\"", "rollos", 30 ],
        [ "Guatas 8\"", "rollos", 20 ],
        [ "Vendas elásticas 3\"", "u", 20 ],
        [ "Vendas elásticas 2\"", "u", 2 ],
        [ "Vendas semielásticas", "u", 30 ],
        [ "Cabestrillo", "u", 4 ],
        [ "Mascarillas para nebulizar", "u", 35 ],
        [ "Mascarillas quirúrgicas", "cajas", 4 ],
        [ "Bránula 20", "u", 20 ],
        [ "Bránula 22", "u", 30 ],
        [ "Bránula 24", "u", 20 ],
        [ "Sello de heparina", "u", 70 ],
        [ "Venoset", "u", 60 ],
        [ "Compresas", "u", 10 ]
      ] },
    { name: "Equipo de enfermería", icon: "stethoscope", color: "teal", infirmary: false,
      description: "Lo que se usa y se devuelve", items: [
        [ "Camilla móvil", "u", 1 ],
        [ "Silla de ruedas", "u", 4, "Se piden a O&M." ],
        [ "Nebulizador", "u", 1 ],
        [ "Balde de 50 cm de profundidad", "u", 2 ]
      ] }
  ].freeze

  def self.load!
    ActiveRecord::Base.transaction { INVENTORIES.sum { |data| load_inventory(data) } }
  end

  def self.load_inventory(data)
    inventory = Inventory.find_by("lower(name) = ?", data[:name].downcase) || Inventory.new(data.slice(:name, :icon, :color, :description))
    inventory.update!(infirmary: inventory.infirmary? || data[:infirmary])
    known = (InventoryItem.medicines.pluck(:name) + inventory.items.pluck(:name)).map { |name| GlobalSearch.normalize(name) }.to_set
    missing = data[:items].reject { |name, *| known.include?(GlobalSearch.normalize(name)) }
    missing.each do |name, unit, quantity, notes|
      inventory.items.create!(name: name, unit: unit, notes: notes)
               .adjust!(delta: quantity, participant: nil, reason: :inicial, note: "Lista de enfermería")
    end
    missing.size
  end
  private_class_method :load_inventory
end
