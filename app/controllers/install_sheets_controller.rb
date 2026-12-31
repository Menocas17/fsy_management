class InstallSheetsController < ApplicationController
  allow_jovenes
  allow_unauthenticated_access

  def show
    videos = VideoTutorial.for_installing.with_attached_file.with_attached_poster.index_by(&:install_platform)
    render partial: "shared/install_sheet_dialog", locals: { videos: videos }
  end
end
