require "test_helper"

# Solo lo crítico de la ficha médica se marca en rojo («Requiere atención»); lo demás es un dato más.
class CriticalMedicalTest < ActionView::TestCase
  include ParticipantsHelper

  test "names what needs attention, with or without accents, also in the diet" do
    assert_equal [ "Alergia", "Asma" ], critical_medical_labels("Alérgica a la penicilina; usa inhalador", "Ninguna")
    assert_equal [ "Alergia" ], critical_medical_labels(nil, "Alergico al mani")
    assert_equal [ "Diabetes", "Epilepsia" ], critical_medical_labels("Diabetes tipo 1, insulina. Convulsiones de niña", "")
  end

  test "everyday notes and «Ninguna» stay out" do
    assert_empty critical_medical_labels("Vitaminas diarias", "Vegetariana")
    assert_empty critical_medical_labels("Ninguna", "ninguna")
    assert_empty critical_medical_labels(nil, nil)
  end
end
