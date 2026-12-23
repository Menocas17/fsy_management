class InstallSheetsController < ApplicationController
  allow_jovenes
  allow_unauthenticated_access

  def show
    render partial: "shared/install_sheet_dialog"
  end
end
