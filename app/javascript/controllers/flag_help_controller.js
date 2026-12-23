import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "dialog" ]

  open({ params: { flag } }) {
    if (window.matchMedia("(hover: hover)").matches) return

    this.dialogTargets.find((dialog) => dialog.dataset.flag === flag)?.showModal()
  }

  close(event) {
    event.currentTarget.closest("dialog")?.close()
  }

  clickOutside(event) {
    if (event.target === event.currentTarget) event.currentTarget.close()
  }
}
