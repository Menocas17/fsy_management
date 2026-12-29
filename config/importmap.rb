pin "application"
pin "tv"
pin "presentation"
pin "@hotwired/turbo-rails", to: "turbo.min.js", preload: true
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers", preload: false
pin "controllers/application", preload: true
pin "controllers", to: "controllers/index.js", preload: true
pin "apexcharts", preload: false
pin "apexcharts/core", to: "apexcharts--core.js", preload: false
pin "jsqr", preload: false
pin "pdfjs-dist", preload: false
pin "@rails/activestorage", to: "activestorage.esm.js", preload: false
pin_all_from "app/javascript/lib", under: "lib"
