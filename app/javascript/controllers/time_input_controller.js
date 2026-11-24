import { Controller } from '@hotwired/stimulus';

// La hora de 1 a 12 con am/pm (UiHelper#time_input): junta hora, minutos y am/pm en el campo oculto «HH:MM»
// de 24 horas que lee el servidor. 12 am es la medianoche (00) y 12 pm el mediodía (12).
export default class extends Controller {
  static targets = ['value', 'hour', 'minute', 'meridiem'];

  connect() {
    this.sync();
  }

  sync() {
    const hour = Number(this.hourTarget.value) % 12 + (this.meridiemTarget.value === 'pm' ? 12 : 0);
    const minute = Number(this.minuteTarget.value);
    this.valueTarget.value = `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`;
  }
}
