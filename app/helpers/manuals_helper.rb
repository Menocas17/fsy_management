module ManualsHelper
  def manual_progress_key(manual)
    "fsy-manual-#{manual.kind}-#{manual.file.blob.checksum}"
  end

  def manual_pdf_url(manual)
    if Rails.configuration.x.public_storage_url.present?
      storage_url(manual.file)
    else
      rails_storage_proxy_path(manual.file)
    end
  end

  def manual_copy_data(manual)
    { kind: manual.kind, version: manual.file.blob.checksum, pdf: manual_pdf_url(manual), size: manual.file.blob.byte_size }
  end

  def manual_section_path(activity, manual, page)
    read_manual_path(manual.kind, pagina: page, seccion: activity.title,
                     volver: agenda_path(date: activity.day, activity_id: activity.id))
  end
end
