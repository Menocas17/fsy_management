module SignedPermits
  KINDS = {
    "registration_form" => { label: "Formulario de inscripción", short: "formulario", slug: "formulario", ficha: :signed_registration_form },
    "authorization" => { label: "Autorización", short: "autorización", slug: "autorizacion", ficha: :signed_authorization }
  }.freeze
  CONTENT_TYPES = (DocumentSubmission::IMAGE_TYPES + %w[application/pdf]).freeze
  SLUGS = KINDS.to_h { |kind, info| [ info[:slug], kind ] }.freeze

  def self.label(kind)
    KINDS.fetch(kind.to_s)[:label]
  end

  def self.kind_for_slug(slug)
    SLUGS.fetch(slug.to_s)
  end

  def self.file_error(blob_or_file, content_type)
    return "tiene que ser una foto o un PDF" unless CONTENT_TYPES.include?(content_type)

    size = blob_or_file.respond_to?(:byte_size) ? blob_or_file.byte_size : blob_or_file.size
    "pesa demasiado: hasta #{DocumentSubmission::MAX_BYTES / 1.megabyte} MB" if size > DocumentSubmission::MAX_BYTES
  end
end
