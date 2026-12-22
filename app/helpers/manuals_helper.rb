module ManualsHelper
  def manual_progress_key(manual)
    "fsy-manual-#{manual.kind}-#{manual.file.blob.checksum}"
  end
end
