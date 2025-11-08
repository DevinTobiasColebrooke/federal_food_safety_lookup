import { Controller } from "@hotwired/stimulus"

// Phase 6.1: Handles debouncing and loading state for USDA search.
export default class extends Controller {
  static targets = ["input", "spinner", "resultsFrame"]
  static values = { debounce: { type: Number, default: 300 } }

  connect() {
    this.timeout = null
    console.log("SearchFormController connected.")
  }

  disconnect() {
    if (this.timeout) {
      clearTimeout(this.timeout)
    }
  }

  // Action: keyup->search-form#handleInput
  handleInput(event) {
    if (this.timeout) {
      clearTimeout(this.timeout)
    }

    this.timeout = setTimeout(() => {
      const value = this.inputTarget.value
      // Only search if the user has typed something meaningful
      if (value.length > 2) {
        this.element.requestSubmit()
      } else if (value.length === 0) {
        // Clear results when the input is empty
        this.element.requestSubmit()
      }
    }, this.debounceValue)
  }

  // Action: submit->search-form#showSpinner
  showSpinner() {
    // Phase 6.1: Displays a spinner
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.remove('hidden')
    }
    // Clear the existing results while loading
    if (this.hasResultsFrameTarget) {
      this.resultsFrameTarget.innerHTML = '<div class="p-4 text-gray-500">Loading...</div>'
    }
  }

  // Called when the Turbo Frame is updated and loading is complete
  hideSpinner() {
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.add('hidden')
    }
  }
}