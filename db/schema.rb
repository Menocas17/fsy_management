# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_31_190000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.integer "category", default: 0, null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "location"
    t.integer "audience", default: 0, null: false
    t.string "target_roles", default: [], null: false, array: true
    t.text "logistics_notes"
    t.text "counselors_notes"
    t.text "youth_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "reminder_sent_at"
    t.text "hotel_notes"
    t.integer "lideres_manual_page"
    t.integer "joven_manual_page"
    t.integer "company_lead", default: 0, null: false
    t.boolean "headcount", default: false, null: false
    t.boolean "staff_only_meal", default: false, null: false
    t.index ["starts_at"], name: "index_activities_on_starts_at"
  end

  create_table "activity_leads", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.uuid "company_id", null: false
    t.uuid "participant_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id", "company_id"], name: "index_activity_leads_on_activity_id_and_company_id", unique: true
    t.index ["company_id"], name: "index_activity_leads_on_company_id"
    t.index ["participant_id"], name: "index_activity_leads_on_participant_id"
  end

  create_table "activity_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.uuid "participant_id"
    t.text "body", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id", "participant_id"], name: "index_activity_notes_on_activity_id_and_participant_id", unique: true
    t.index ["activity_id"], name: "index_activity_notes_on_activity_id_for_the_hotel", unique: true, where: "(participant_id IS NULL)"
    t.index ["participant_id"], name: "index_activity_notes_on_participant_id"
  end

  create_table "activity_responsibles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.uuid "participant_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id", "participant_id"], name: "index_activity_responsibles_on_activity_id_and_participant_id", unique: true
    t.index ["activity_id"], name: "index_activity_responsibles_on_activity_id"
    t.index ["participant_id"], name: "index_activity_responsibles_on_participant_id"
  end

  create_table "activity_tasks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.string "text", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id"], name: "index_activity_tasks_on_activity_id"
  end

  create_table "alert_dismissals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "alert_id", null: false
    t.datetime "created_at", null: false
    t.index ["alert_id"], name: "index_alert_dismissals_on_alert_id"
    t.index ["user_id", "alert_id"], name: "index_alert_dismissals_on_user_id_and_alert_id", unique: true
  end

  create_table "alerts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "sender_id"
    t.string "sender_name", null: false
    t.string "title", null: false
    t.text "body", null: false
    t.integer "audience", default: 0, null: false
    t.string "target_roles", default: [], null: false, array: true
    t.integer "priority", default: 0, null: false
    t.boolean "send_email", default: false, null: false
    t.integer "source", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "activity_id"
    t.uuid "recipient_id"
    t.string "link_path"
    t.uuid "recipient_ids", default: [], null: false, array: true
    t.index ["activity_id"], name: "index_alerts_on_activity_id"
    t.index ["created_at"], name: "index_alerts_on_created_at"
    t.index ["recipient_id"], name: "index_alerts_on_recipient_id"
    t.index ["recipient_ids"], name: "index_alerts_on_recipient_ids", using: :gin
    t.index ["sender_id"], name: "index_alerts_on_sender_id"
    t.index ["target_roles"], name: "index_alerts_on_target_roles", using: :gin
  end

  create_table "app_settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_app_settings_on_key", unique: true
  end

  create_table "assignments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "participant_id", null: false
    t.uuid "activity_id"
    t.uuid "assigned_by_id"
    t.string "assigned_by_name", null: false
    t.string "title"
    t.text "details"
    t.datetime "starts_at"
    t.string "location"
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "confirmed_at"
    t.index ["activity_id"], name: "index_assignments_on_activity_id"
    t.index ["assigned_by_id"], name: "index_assignments_on_assigned_by_id"
    t.index ["participant_id"], name: "index_assignments_on_participant_id"
  end

  create_table "audit_logs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "actor_id"
    t.string "actor_name", null: false
    t.string "action", null: false
    t.integer "category", null: false
    t.string "summary", null: false
    t.string "target_type"
    t.uuid "target_id"
    t.string "target_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_audit_logs_on_actor_id"
    t.index ["category"], name: "index_audit_logs_on_category"
    t.index ["created_at"], name: "index_audit_logs_on_created_at"
    t.index ["target_type", "target_id"], name: "index_audit_logs_on_target_type_and_target_id"
  end

  create_table "auxiliar_companies", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "bed_holds", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "room_id", null: false
    t.string "name", null: false
    t.string "note"
    t.integer "gender"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["room_id"], name: "index_bed_holds_on_room_id"
  end

  create_table "bishop_links", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "stake", null: false
    t.integer "ward", null: false
    t.string "bishop_name"
    t.string "token", null: false
    t.date "expires_on", null: false
    t.datetime "revoked_at"
    t.string "created_by_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "requests", default: 0, null: false
    t.boolean "asks_permits", default: false, null: false
    t.index ["token"], name: "index_bishop_links_on_token", unique: true
  end

  create_table "checkins", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "participant_id", null: false
    t.uuid "recorded_by_id"
    t.string "recorded_by_name", null: false
    t.datetime "recorded_at", null: false
    t.integer "source", default: 0, null: false
    t.string "client_token"
    t.index ["client_token"], name: "index_checkins_on_client_token", unique: true
    t.index ["participant_id"], name: "index_checkins_on_participant_id", unique: true
    t.index ["recorded_at"], name: "index_checkins_on_recorded_at"
    t.index ["recorded_by_id"], name: "index_checkins_on_recorded_by_id"
  end

  create_table "companies", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.uuid "auxiliar_company_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "number"
    t.string "nickname"
    t.integer "dining_hall"
    t.index ["auxiliar_company_id"], name: "index_companies_on_auxiliar_company_id"
    t.index ["number"], name: "index_companies_on_number", unique: true
  end

  create_table "document_submissions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "bishop_link_id", null: false
    t.uuid "participant_id"
    t.string "typed_name"
    t.date "typed_birth_date"
    t.integer "document_type"
    t.string "document_number"
    t.integer "status", default: 0, null: false
    t.string "reviewed_by_name"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "includes_document", default: true, null: false
    t.index ["bishop_link_id"], name: "index_document_submissions_on_bishop_link_id"
    t.index ["participant_id"], name: "index_document_submissions_on_participant_id"
    t.index ["status"], name: "index_document_submissions_on_status"
  end

  create_table "expense_categories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.bigint "budget_cents"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "icon", default: "wallet", null: false
    t.string "color", default: "primary", null: false
    t.index "lower((name)::text)", name: "index_expense_categories_on_lower_name", unique: true
  end

  create_table "expenses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "expense_category_id"
    t.uuid "logistics_area_id"
    t.string "concept", null: false
    t.string "vendor"
    t.text "notes"
    t.string "currency", default: "NIO", null: false
    t.decimal "exchange_rate", precision: 10, scale: 4, default: "1.0", null: false
    t.bigint "estimated_cents", null: false
    t.date "planned_on"
    t.bigint "actual_cents"
    t.date "spent_on"
    t.integer "payment_method"
    t.integer "status", default: 0, null: false
    t.uuid "presented_by_id"
    t.string "presented_by_name", null: false
    t.uuid "approved_by_id"
    t.string "approved_by_name"
    t.datetime "approved_at"
    t.uuid "rejected_by_id"
    t.string "rejected_by_name"
    t.datetime "rejected_at"
    t.text "rejection_reason"
    t.text "justification"
    t.uuid "justified_by_id"
    t.string "justified_by_name"
    t.datetime "justified_at"
    t.text "justification_rejection"
    t.uuid "consolidated_by_id"
    t.string "consolidated_by_name"
    t.datetime "consolidated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approved_by_id"], name: "index_expenses_on_approved_by_id"
    t.index ["consolidated_by_id"], name: "index_expenses_on_consolidated_by_id"
    t.index ["expense_category_id"], name: "index_expenses_on_expense_category_id"
    t.index ["justified_by_id"], name: "index_expenses_on_justified_by_id"
    t.index ["logistics_area_id"], name: "index_expenses_on_logistics_area_id"
    t.index ["presented_by_id"], name: "index_expenses_on_presented_by_id"
    t.index ["rejected_by_id"], name: "index_expenses_on_rejected_by_id"
    t.index ["status"], name: "index_expenses_on_status"
  end

  create_table "hallways", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.integer "gender"
    t.boolean "long", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_hallways_on_name", unique: true
  end

  create_table "headcounts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.uuid "company_id", null: false
    t.uuid "missing_ids", default: [], null: false, array: true
    t.string "taken_by_name", null: false
    t.datetime "taken_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id", "company_id"], name: "index_headcounts_on_activity_id_and_company_id", unique: true
    t.index ["company_id"], name: "index_headcounts_on_company_id"
  end

  create_table "infirmary_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "infirmary_visit_id", null: false
    t.uuid "author_id"
    t.string "author_name", null: false
    t.text "body"
    t.boolean "medication", default: false, null: false
    t.jsonb "vitals", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_infirmary_notes_on_author_id"
    t.index ["infirmary_visit_id"], name: "index_infirmary_notes_on_infirmary_visit_id"
  end

  create_table "infirmary_visits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "participant_id", null: false
    t.integer "status", default: 0, null: false
    t.integer "reason", null: false
    t.text "reason_detail"
    t.datetime "announced_at"
    t.uuid "announced_by_id"
    t.string "announced_by_name"
    t.datetime "admitted_at"
    t.uuid "admitted_by_id"
    t.string "admitted_by_name"
    t.datetime "discharged_at"
    t.uuid "discharged_by_id"
    t.string "discharged_by_name"
    t.integer "disposition"
    t.text "discharge_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["admitted_by_id"], name: "index_infirmary_visits_on_admitted_by_id"
    t.index ["announced_by_id"], name: "index_infirmary_visits_on_announced_by_id"
    t.index ["discharged_at"], name: "index_infirmary_visits_on_discharged_at"
    t.index ["discharged_by_id"], name: "index_infirmary_visits_on_discharged_by_id"
    t.index ["participant_id"], name: "index_infirmary_visits_on_participant_id"
    t.index ["participant_id"], name: "index_infirmary_visits_one_open_per_participant", unique: true, where: "(discharged_at IS NULL)"
  end

  create_table "inventories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "description"
    t.string "color", default: "primary", null: false
    t.string "icon", default: "package", null: false
    t.string "code_prefix", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "infirmary", default: false, null: false
    t.index ["code_prefix"], name: "index_inventories_on_code_prefix", unique: true
    t.index ["name"], name: "index_inventories_on_name", unique: true
  end

  create_table "inventory_items", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "inventory_id", null: false
    t.string "name", null: false
    t.string "code", null: false
    t.string "unit", default: "u", null: false
    t.integer "minimum", default: 0, null: false
    t.integer "quantity", default: 0, null: false
    t.string "location"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_inventory_items_on_code", unique: true
    t.index ["inventory_id", "name"], name: "index_inventory_items_on_inventory_id_and_name"
    t.index ["inventory_id"], name: "index_inventory_items_on_inventory_id"
  end

  create_table "inventory_movements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "inventory_item_id", null: false
    t.uuid "participant_id"
    t.string "participant_name", null: false
    t.integer "delta", null: false
    t.integer "reason", default: 0, null: false
    t.integer "source", default: 0, null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "infirmary_note_id"
    t.index ["infirmary_note_id"], name: "index_inventory_movements_on_infirmary_note_id"
    t.index ["inventory_item_id", "created_at"], name: "index_inventory_movements_on_inventory_item_id_and_created_at"
    t.index ["inventory_item_id"], name: "index_inventory_movements_on_inventory_item_id"
    t.index ["participant_id"], name: "index_inventory_movements_on_participant_id"
  end

  create_table "login_attempts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email_address", null: false
    t.uuid "user_id"
    t.integer "result", default: 0, null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_login_attempts_on_created_at"
    t.index ["user_id"], name: "index_login_attempts_on_user_id"
  end

  create_table "logistics_areas", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "checkin", default: false, null: false
    t.boolean "finance", default: false, null: false
    t.boolean "food", default: false, null: false
    t.boolean "nursing", default: false, null: false
    t.string "menu_button"
    t.index ["name"], name: "index_logistics_areas_on_name", unique: true
  end

  create_table "manuals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "kind", null: false
    t.string "uploaded_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind"], name: "index_manuals_on_kind", unique: true
  end

  create_table "meal_servings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "meal_id", null: false
    t.uuid "participant_id"
    t.uuid "recorded_by_id"
    t.string "recorded_by_name", null: false
    t.integer "station", default: 0, null: false
    t.integer "kind", default: 0, null: false
    t.integer "quantity", default: 1, null: false
    t.string "note"
    t.boolean "trial", default: false, null: false
    t.string "client_token", null: false
    t.datetime "recorded_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["client_token"], name: "index_meal_servings_on_client_token", unique: true
    t.index ["meal_id", "participant_id", "station", "trial"], name: "index_meal_servings_on_first_plate", unique: true, where: "(kind = ANY (ARRAY[0, 2]))"
    t.index ["meal_id"], name: "index_meal_servings_on_meal_id"
    t.index ["participant_id"], name: "index_meal_servings_on_participant_id"
    t.index ["recorded_by_id"], name: "index_meal_servings_on_recorded_by_id"
  end

  create_table "meals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_id", null: false
    t.integer "planned"
    t.string "planned_note"
    t.string "planned_by_name"
    t.datetime "planned_at"
    t.integer "confirmed_for"
    t.string "confirmed_by_name"
    t.datetime "confirmed_at"
    t.boolean "repeats_open", default: false, null: false
    t.integer "prepared"
    t.integer "leftover"
    t.integer "served_by_hand"
    t.string "closing_note"
    t.string "hotel_closed_by_name"
    t.datetime "hotel_closed_at"
    t.string "food_closed_by_name"
    t.datetime "food_closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_id"], name: "index_meals_on_activity_id", unique: true
  end

  create_table "memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "associable_type", null: false
    t.uuid "associable_id", null: false
    t.uuid "participant_id", null: false
    t.integer "role", null: false
    t.integer "gender", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["associable_type", "associable_id", "role", "gender"], name: "idx_memberships_gender_uniqueness", unique: true
    t.index ["associable_type", "associable_id"], name: "index_memberships_on_associable"
    t.index ["participant_id"], name: "index_memberships_on_participant_id"
  end

  create_table "night_attendance_marks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "night_attendance_id", null: false
    t.uuid "participant_id", null: false
    t.integer "status", null: false
    t.integer "absence_reason"
    t.string "absence_detail"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["night_attendance_id", "participant_id"], name: "idx_on_night_attendance_id_participant_id_5159a1e4de", unique: true
    t.index ["night_attendance_id"], name: "index_night_attendance_marks_on_night_attendance_id"
    t.index ["participant_id"], name: "index_night_attendance_marks_on_participant_id"
  end

  create_table "night_attendances", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.date "night_on", null: false
    t.integer "gender", null: false
    t.uuid "taken_by_id"
    t.string "taken_by_name", null: false
    t.datetime "confirmed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "night_on", "gender"], name: "index_night_attendances_on_company_id_and_night_on_and_gender", unique: true
    t.index ["company_id"], name: "index_night_attendances_on_company_id"
    t.index ["night_on"], name: "index_night_attendances_on_night_on"
    t.index ["taken_by_id"], name: "index_night_attendances_on_taken_by_id"
  end

  create_table "page_visits", force: :cascade do |t|
    t.uuid "user_id"
    t.string "actor_name", null: false
    t.uuid "participant_id"
    t.string "title"
    t.string "path", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_page_visits_on_created_at"
    t.index ["participant_id", "created_at"], name: "index_page_visits_on_participant_id_and_created_at"
    t.index ["user_id", "created_at"], name: "index_page_visits_on_user_and_time"
    t.index ["user_id"], name: "index_page_visits_on_user_id"
  end

  create_table "participant_import_rows", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "participant_import_id", null: false
    t.integer "row_number", null: false
    t.jsonb "values", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.jsonb "issues", default: [], null: false
    t.uuid "participant_id"
    t.string "resolved_by_name"
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["participant_id"], name: "index_participant_import_rows_on_participant_id"
    t.index ["participant_import_id", "status"], name: "idx_on_participant_import_id_status_d5a7a48eac"
    t.index ["participant_import_id"], name: "index_participant_import_rows_on_participant_import_id"
  end

  create_table "participant_imports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "filename", null: false
    t.uuid "uploaded_by_id"
    t.string "uploaded_by_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["uploaded_by_id"], name: "index_participant_imports_on_uploaded_by_id"
  end

  create_table "participants", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "rol"
    t.string "first_name"
    t.string "last_name"
    t.integer "age"
    t.integer "stake"
    t.integer "ward"
    t.date "date_of_inscription"
    t.integer "shirt_number"
    t.string "room"
    t.jsonb "person_in_charge"
    t.jsonb "medical_info"
    t.text "additional_instructions"
    t.string "identity_document"
    t.integer "gender"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "contact_info"
    t.uuid "company_id"
    t.uuid "logistics_area_id"
    t.string "code"
    t.string "preferred_name"
    t.date "birth_date"
    t.string "other_stake"
    t.string "other_ward"
    t.boolean "practice", default: false, null: false
    t.string "registration_status"
    t.datetime "reserved_at"
    t.integer "event_attendance"
    t.datetime "event_attendance_at"
    t.string "event_attendance_by"
    t.uuid "left_company_id"
    t.string "left_room"
    t.index ["code"], name: "index_participants_on_code", unique: true
    t.index ["company_id"], name: "index_participants_on_company_id"
    t.index ["left_company_id"], name: "index_participants_on_left_company_id"
    t.index ["logistics_area_id"], name: "index_participants_on_logistics_area_id"
    t.index ["practice"], name: "index_participants_on_practice", where: "practice"
    t.index ["reserved_at"], name: "index_participants_on_reserved_at", where: "(reserved_at IS NOT NULL)"
    t.index ["rol", "gender"], name: "index_participants_one_leader_per_gender", unique: true, where: "((rol = ANY (ARRAY[0, 1, 7])) AND (gender IS NOT NULL) AND (reserved_at IS NULL))"
  end

  create_table "push_subscriptions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "endpoint", null: false
    t.string "p256dh_key", null: false
    t.string "auth_key", null: false
    t.string "device"
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "registration_links", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "token", null: false
    t.integer "rol", null: false
    t.uuid "logistics_area_id"
    t.string "title"
    t.date "expires_on", null: false
    t.datetime "revoked_at"
    t.string "created_by_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["logistics_area_id"], name: "index_registration_links_on_logistics_area_id"
    t.index ["token"], name: "index_registration_links_on_token", unique: true
  end

  create_table "room_conditions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "number", null: false
    t.integer "kind", default: 0, null: false
    t.integer "strength", default: 0, null: false
    t.boolean "negated", default: false, null: false
    t.boolean "active", default: true, null: false
    t.jsonb "who", default: [], null: false
    t.jsonb "place", default: [], null: false
    t.jsonb "settings", default: {}, null: false
    t.string "created_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["number"], name: "index_room_conditions_on_number", unique: true
  end

  create_table "room_rules", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "participant_id", null: false
    t.uuid "other_id", null: false
    t.integer "number", null: false
    t.integer "kind", null: false
    t.string "note"
    t.string "created_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["number"], name: "index_room_rules_on_number", unique: true
    t.index ["other_id"], name: "index_room_rules_on_other_id"
    t.index ["participant_id", "other_id", "kind"], name: "index_room_rules_on_participant_id_and_other_id_and_kind", unique: true
    t.index ["participant_id"], name: "index_room_rules_on_participant_id"
  end

  create_table "rooms", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "hallway_id", null: false
    t.string "number", null: false
    t.integer "position", default: 0, null: false
    t.integer "capacity", default: 4, null: false
    t.integer "purpose", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["hallway_id"], name: "index_rooms_on_hallway_id"
    t.index ["number"], name: "index_rooms_on_number", unique: true
  end

  create_table "self_registrations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "registration_link_id", null: false
    t.uuid "participant_id"
    t.string "full_name", null: false
    t.jsonb "answers", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.string "rejection_reason"
    t.string "reviewed_by_name"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["participant_id"], name: "index_self_registrations_on_participant_id"
    t.index ["registration_link_id"], name: "index_self_registrations_on_registration_link_id"
    t.index ["status"], name: "index_self_registrations_on_status"
  end

  create_table "sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "stake_followers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "participant_id", null: false
    t.integer "stake", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["participant_id", "stake"], name: "index_stake_followers_on_participant_id_and_stake", unique: true
    t.index ["participant_id"], name: "index_stake_followers_on_participant_id"
    t.index ["stake"], name: "index_stake_followers_on_stake"
  end

  create_table "survey_responses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "survey_id", null: false
    t.uuid "participant_id", null: false
    t.jsonb "answers", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["participant_id"], name: "index_survey_responses_on_participant_id"
    t.index ["survey_id", "participant_id"], name: "index_survey_responses_on_survey_id_and_participant_id", unique: true
    t.index ["survey_id"], name: "index_survey_responses_on_survey_id"
  end

  create_table "surveys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.jsonb "fields", default: [], null: false
    t.integer "audience", default: 0, null: false
    t.string "target_roles", default: [], null: false, array: true
    t.integer "status", default: 0, null: false
    t.date "closes_on"
    t.uuid "created_by_id"
    t.string "created_by_name"
    t.datetime "published_at"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_surveys_on_created_by_id"
    t.index ["status"], name: "index_surveys_on_status"
  end

  create_table "task_checks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "activity_task_id", null: false
    t.uuid "company_id"
    t.uuid "participant_id"
    t.boolean "done", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["activity_task_id", "company_id"], name: "index_task_checks_on_activity_task_id_and_company_id", unique: true, where: "(company_id IS NOT NULL)"
    t.index ["activity_task_id", "participant_id"], name: "index_task_checks_on_activity_task_id_and_participant_id", unique: true, where: "(company_id IS NULL)"
    t.index ["company_id"], name: "index_task_checks_on_company_id"
    t.index ["participant_id"], name: "index_task_checks_on_participant_id"
  end

  create_table "training_attendances", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "training_id", null: false
    t.uuid "participant_id", null: false
    t.uuid "recorded_by_id"
    t.string "recorded_by_name", null: false
    t.datetime "recorded_at", null: false
    t.integer "source", default: 0, null: false
    t.string "client_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["client_token"], name: "index_training_attendances_on_client_token", unique: true
    t.index ["participant_id"], name: "index_training_attendances_on_participant_id"
    t.index ["recorded_by_id"], name: "index_training_attendances_on_recorded_by_id"
    t.index ["training_id", "participant_id"], name: "index_training_attendances_on_training_id_and_participant_id", unique: true
    t.index ["training_id"], name: "index_training_attendances_on_training_id"
  end

  create_table "trainings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.date "held_on", null: false
    t.string "location"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["held_on"], name: "index_trainings_on_held_on", unique: true
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "participant_id"
    t.datetime "alerts_read_at"
    t.boolean "superadmin", default: false, null: false
    t.datetime "first_signed_in_at"
    t.datetime "alerts_cleared_at"
    t.boolean "simple_mode", default: true, null: false
    t.datetime "tutorial_completed_at"
    t.boolean "full_access_granted", default: false, null: false
    t.string "theme"
    t.datetime "theme_greeted_at"
    t.boolean "checkin_access_granted", default: false, null: false
    t.string "hotel_name"
    t.boolean "night_panel_access_granted", default: false, null: false
    t.string "access_grants", default: [], null: false, array: true
    t.datetime "app_installed_at"
    t.datetime "video_tutorial_seen_at"
    t.datetime "getting_started_hidden_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["participant_id"], name: "index_users_on_participant_id", unique: true
  end

  create_table "video_tutorials", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.integer "category", default: 0, null: false
    t.string "roles", default: [], null: false, array: true
    t.string "permission"
    t.integer "duration_seconds"
    t.string "uploaded_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "install_platform"
    t.index ["category", "created_at"], name: "index_video_tutorials_on_category_and_created_at"
    t.index ["install_platform"], name: "index_video_tutorials_on_install_platform", unique: true
  end

  create_table "videos", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.integer "audience", default: 0, null: false
    t.integer "duration_seconds"
    t.string "uploaded_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_videos_on_created_at"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activity_leads", "activities", on_delete: :cascade
  add_foreign_key "activity_leads", "companies", on_delete: :cascade
  add_foreign_key "activity_leads", "participants", on_delete: :cascade
  add_foreign_key "activity_notes", "activities", on_delete: :cascade
  add_foreign_key "activity_notes", "participants", on_delete: :cascade
  add_foreign_key "activity_responsibles", "activities"
  add_foreign_key "activity_responsibles", "participants", on_delete: :cascade
  add_foreign_key "activity_tasks", "activities", on_delete: :cascade
  add_foreign_key "alert_dismissals", "alerts", on_delete: :cascade
  add_foreign_key "alert_dismissals", "users", on_delete: :cascade
  add_foreign_key "alerts", "activities", on_delete: :nullify
  add_foreign_key "alerts", "participants", column: "recipient_id", on_delete: :cascade
  add_foreign_key "alerts", "participants", column: "sender_id", on_delete: :nullify
  add_foreign_key "assignments", "activities", on_delete: :nullify
  add_foreign_key "assignments", "participants"
  add_foreign_key "assignments", "participants", column: "assigned_by_id", on_delete: :nullify
  add_foreign_key "audit_logs", "participants", column: "actor_id", on_delete: :nullify
  add_foreign_key "bed_holds", "rooms", on_delete: :cascade
  add_foreign_key "checkins", "participants"
  add_foreign_key "checkins", "participants", column: "recorded_by_id", on_delete: :nullify
  add_foreign_key "companies", "auxiliar_companies"
  add_foreign_key "document_submissions", "bishop_links"
  add_foreign_key "document_submissions", "participants", on_delete: :nullify
  add_foreign_key "expenses", "expense_categories"
  add_foreign_key "expenses", "logistics_areas"
  add_foreign_key "expenses", "participants", column: "approved_by_id", on_delete: :nullify
  add_foreign_key "expenses", "participants", column: "consolidated_by_id", on_delete: :nullify
  add_foreign_key "expenses", "participants", column: "justified_by_id", on_delete: :nullify
  add_foreign_key "expenses", "participants", column: "presented_by_id", on_delete: :nullify
  add_foreign_key "expenses", "participants", column: "rejected_by_id", on_delete: :nullify
  add_foreign_key "headcounts", "activities", on_delete: :cascade
  add_foreign_key "headcounts", "companies", on_delete: :cascade
  add_foreign_key "infirmary_notes", "infirmary_visits"
  add_foreign_key "infirmary_notes", "participants", column: "author_id", on_delete: :nullify
  add_foreign_key "infirmary_visits", "participants"
  add_foreign_key "infirmary_visits", "participants", column: "admitted_by_id", on_delete: :nullify
  add_foreign_key "infirmary_visits", "participants", column: "announced_by_id", on_delete: :nullify
  add_foreign_key "infirmary_visits", "participants", column: "discharged_by_id", on_delete: :nullify
  add_foreign_key "inventory_items", "inventories"
  add_foreign_key "inventory_movements", "infirmary_notes", on_delete: :nullify
  add_foreign_key "inventory_movements", "inventory_items"
  add_foreign_key "inventory_movements", "participants", on_delete: :nullify
  add_foreign_key "login_attempts", "users", on_delete: :nullify
  add_foreign_key "meal_servings", "meals", on_delete: :cascade
  add_foreign_key "meal_servings", "participants", column: "recorded_by_id", on_delete: :nullify
  add_foreign_key "meal_servings", "participants", on_delete: :nullify
  add_foreign_key "meals", "activities", on_delete: :cascade
  add_foreign_key "memberships", "participants"
  add_foreign_key "night_attendance_marks", "night_attendances", on_delete: :cascade
  add_foreign_key "night_attendance_marks", "participants", on_delete: :cascade
  add_foreign_key "night_attendances", "companies", on_delete: :cascade
  add_foreign_key "night_attendances", "participants", column: "taken_by_id", on_delete: :nullify
  add_foreign_key "page_visits", "users", on_delete: :nullify
  add_foreign_key "participant_import_rows", "participant_imports", on_delete: :cascade
  add_foreign_key "participant_import_rows", "participants", on_delete: :nullify
  add_foreign_key "participant_imports", "participants", column: "uploaded_by_id", on_delete: :nullify
  add_foreign_key "participants", "companies"
  add_foreign_key "participants", "companies", column: "left_company_id", on_delete: :nullify
  add_foreign_key "participants", "logistics_areas", on_delete: :nullify
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "registration_links", "logistics_areas", on_delete: :nullify
  add_foreign_key "room_rules", "participants", column: "other_id", on_delete: :cascade
  add_foreign_key "room_rules", "participants", on_delete: :cascade
  add_foreign_key "rooms", "hallways"
  add_foreign_key "self_registrations", "participants", on_delete: :nullify
  add_foreign_key "self_registrations", "registration_links"
  add_foreign_key "sessions", "users"
  add_foreign_key "stake_followers", "participants"
  add_foreign_key "survey_responses", "participants", on_delete: :cascade
  add_foreign_key "survey_responses", "surveys", on_delete: :cascade
  add_foreign_key "surveys", "participants", column: "created_by_id", on_delete: :nullify
  add_foreign_key "task_checks", "activity_tasks", on_delete: :cascade
  add_foreign_key "task_checks", "companies", on_delete: :cascade
  add_foreign_key "task_checks", "participants", on_delete: :nullify
  add_foreign_key "training_attendances", "participants"
  add_foreign_key "training_attendances", "participants", column: "recorded_by_id", on_delete: :nullify
  add_foreign_key "training_attendances", "trainings"
  add_foreign_key "users", "participants"
end
