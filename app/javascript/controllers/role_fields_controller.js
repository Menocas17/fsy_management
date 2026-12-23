import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "role", "field" ]

  toggle() {
    const role = this.roleTarget.value

    this.fieldTargets.forEach((field) => {
      const shown = field.dataset.roles.split(" ").includes(role)
      field.hidden = !shown
      field.querySelectorAll("input, select, textarea").forEach((input) => { input.disabled = !shown })
    })
  }
}
