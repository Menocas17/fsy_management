// Import and register all your controllers from the importmap via controllers/**/*_controller
import { application } from "controllers/application"
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading"
// Cada controlador se descarga la primera vez que aparece en una página (data-controller), no todos al entrar:
// el escáner, el lector de PDF o el tutorial no viajan a quien solo abre la agenda.
lazyLoadControllersFrom("controllers", application)
