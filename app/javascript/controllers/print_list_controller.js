import { Controller } from "@hotwired/stimulus"

// El botón «Imprimir» de las listas de Jóvenes y Staff vive en la cabecera, fuera del frame de la tabla: los
// filtros cambian la dirección (turbo-action advance) sin redibujarlo. Cada vez que el frame carga, el enlace
// toma la dirección de la lista con sus filtros, en .pdf y sin la página (se imprime la lista entera).
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this)
    document.addEventListener("turbo:frame-load", this.update)
    this.update()
  }

  disconnect() {
    document.removeEventListener("turbo:frame-load", this.update)
  }

  update() {
    const params = new URLSearchParams(window.location.search)
    params.delete("page")
    const query = params.toString()
    this.element.href = `${window.location.pathname.replace(/\.pdf$/, "")}.pdf${query ? `?${query}` : ""}`
  }
}
