require "test_helper"

class InfirmaryStockTest < ActiveSupport::TestCase
  test "loads the nurses' list with its stock, once, without touching what is already there" do
    existing = Inventory.create!(name: "medicamentos").items.create!(name: "Acetaminofen 500 MG", unit: "tabletas")
    existing.adjust!(delta: 7, participant: nil, reason: :inicial)
    listed = InfirmaryStock::INVENTORIES.sum { |data| data[:items].size }

    assert_equal listed - 1, InfirmaryStock.load!
    assert_equal 7, existing.reload.quantity
    loratadine = InventoryItem.medicines.find_by!(name: "Loratadina 10 mg")
    assert_equal existing.inventory, loratadine.inventory
    assert_equal [ 200, "tabletas" ], [ loratadine.quantity, loratadine.unit ]
    assert_not Inventory.find_by!(name: "Equipo de enfermería").infirmary?

    assert_no_difference([ "InventoryItem.count", "InventoryMovement.count" ]) { assert_equal 0, InfirmaryStock.load! }
  end
end
