# Render corta a 512 MB: libvips de fábrica abre un hilo por núcleo y cachea operaciones, y una foto de 12 MP lo dejaba sin memoria.
ActiveSupport.on_load(:active_storage_blob) do
  require "vips"
  Vips.concurrency_set(1)
  Vips.cache_set_max(0)
end

Rails.application.config.x.image_job_concurrency =
  case (value = ENV.fetch("IMAGE_JOB_CONCURRENCY", "1"))
  when "auto" then [ Etc.nprocessors - 1, 1 ].max
  else [ value.to_i, 1 ].max
  end

Rails.application.config.to_prepare do
  [ ActiveStorage::AnalyzeJob, ActiveStorage::TransformJob ].each do |job|
    job.queue_as :images
    job.limits_concurrency key: "images", group: "ActiveStorageImages", to: Rails.application.config.x.image_job_concurrency
  end
end

Rails.application.config.to_prepare do
  ActiveStorage::TransformJob.after_perform do |job|
    blob = job.arguments.first
    blob.attachments.where(record_type: "Participant").includes(:record).each { |attachment| attachment.record&.touch }
  end
end
