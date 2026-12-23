# Los formularios públicos de los obispos: un enlace por barrio (bishop_links) por el que mandan, sin iniciar
# sesión, el documento de identidad de cada joven con su foto (document_submissions). Nada toca la ficha hasta
# que alguien con acceso total lo revisa y lo aprueba.
class CreateBishopForms < ActiveRecord::Migration[8.1]
  def change
    create_table :bishop_links, id: :uuid do |t|
      t.integer :stake, null: false
      t.integer :ward, null: false
      t.string :bishop_name
      t.string :token, null: false
      t.date :expires_on, null: false
      # Qué pide: el documento y la foto del joven, solo la foto o solo el documento (BishopLink::REQUESTS).
      t.integer :requests, null: false, default: 0
      t.datetime :revoked_at
      t.string :created_by_name, null: false
      t.timestamps
    end
    add_index :bishop_links, :token, unique: true

    create_table :document_submissions, id: :uuid do |t|
      t.references :bishop_link, type: :uuid, null: false, foreign_key: true
      t.references :participant, type: :uuid, foreign_key: { on_delete: :nullify }
      # «No está en la lista»: el obispo escribe a quién manda, y el revisor busca la ficha.
      t.string :typed_name
      t.date :typed_birth_date
      # Sin documento cuando solo se pidió la foto (el enlace no lo pide, o la ficha ya tiene el número).
      t.boolean :includes_document, null: false, default: true
      t.integer :document_type
      t.string :document_number
      t.integer :status, null: false, default: 0
      t.string :reviewed_by_name
      t.datetime :reviewed_at
      t.timestamps
    end
    add_index :document_submissions, :status
  end
end
