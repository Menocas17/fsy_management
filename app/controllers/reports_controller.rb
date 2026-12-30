class ReportsController < ApplicationController
  before_action :require_reports_access!
  before_action :require_participant_reports!, only: %i[participants rooms rooms_workbook agenda badges birthdays bishops]
  skip_before_action :require_reports_access!, only: %i[trainings expenses expenses_workbook]
  before_action :require_finance_viewer!, only: %i[expenses expenses_workbook]
  before_action :require_counselor_company_revealed!, only: :trainings
  before_action :require_logistics_reports!, only: %i[inventory labels]

  def index
  end

  def participants
    send_report ParticipantsReport.new(scope: params[:scope])
  end

  def rooms
    send_report RoomsReport.new
  end

  def rooms_workbook
    send_workbook RoomsWorkbook.new
  end

  def agenda
    send_report AgendaReport.new
  end

  def badges
    send_report BadgeLabelsReport.new(scope: params[:scope], company: Company.find_by(id: params[:company]),
                                      qr_url: ->(participant) { participant_url(participant) })
  end

  def birthdays
    send_report BirthdaysReport.new(scope: params[:scope])
  end

  def bishops
    send_report BishopsReport.new
  end

  def trainings
    send_report TrainingAttendanceReport.new(training: Training.find_by(id: params[:training]))
  end

  def inventory
    send_report InventoryReport.new(inventory: requested_inventory)
  end

  def expenses
    send_report ExpensesReport.new
  end

  def expenses_workbook
    send_workbook ExpensesWorkbook.new
  end

  def labels
    send_report InventoryLabelsReport.new(inventory: requested_inventory)
  end

  private
    def requested_inventory
      Inventory.find_by(id: params[:inventory])
    end

    def send_workbook(workbook)
      send_data workbook.render, filename: workbook.filename, type: workbook.class::CONTENT_TYPE, disposition: "attachment"
    end

    def send_report(report)
      send_data report.render, filename: report.filename, type: "application/pdf", disposition: "inline"
    end
end
