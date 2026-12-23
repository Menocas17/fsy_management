# Pin npm packages by running ./bin/importmap

pin "application"
pin "tv"
pin "@hotwired/turbo-rails", to: "turbo.min.js", preload: true
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
# Sin preload: los carga lazyLoadControllersFrom cuando hacen falta. El arranque (application, index) sí se precarga.
pin_all_from "app/javascript/controllers", under: "controllers", preload: false
pin "controllers/application", preload: true
pin "controllers", to: "controllers/index.js", preload: true
# Pesados y de pocas pantallas: sin modulepreload, sus controladores los importan cuando hacen falta.
pin "apexcharts", preload: false # @7.3.0
pin "apexcharts/core", to: "apexcharts--core.js", preload: false # @7.3.0
pin "jsqr", preload: false # @1.4.0
# El lector de manuales (pdf_reader_controller.js): la versión legacy de PDF.js, que funciona en teléfonos viejos.
# Su worker (vendor/javascript/pdfjs-worker.js) se sirve aparte, como archivo propio (ManualsController#read).
pin "pdfjs-dist", preload: false # @4.10.38
# La subida directa de la foto de perfil (avatar_preview_controller.js); viene con Rails.
pin "@rails/activestorage", to: "activestorage.esm.js", preload: false
pin_all_from "app/javascript/lib", under: "lib"
