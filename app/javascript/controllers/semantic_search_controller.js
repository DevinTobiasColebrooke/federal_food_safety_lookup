import { Controller } from "@hotwired/stimulus"

// Phase 6.1: Handles debouncing for semantic search.
export default class extends Controller {
  static targets = ["input", "spinner", "resultsFrame"]
  static values = { debounce: { type: Number, default: 500 } }

  connect() {
    this.timeout = null
    console.log("SemanticSearchController connected.")
  }

  disconnect() {
    if (this.timeout) {
      clearTimeout(this.timeout)
    }
  }
  
  // Action: keyup->semantic-search#handleSemanticInput
  handleSemanticInput(event) {
    if (this.timeout) {
      clearTimeout(this.timeout)
    }

    this.timeout = setTimeout(() => {
      const value = this.inputTarget.value
      if (value.length > 5) {
        this.element.requestSubmit()
      } else if (value.length === 0) {
        this.element.requestSubmit() // Submit empty query to clear results
      }
    }, this.debounceValue)
  }
  
  // Action: submit->semantic-search#showSpinner
  showSpinner() {
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.remove('hidden')
    }
    // Clear the existing results while loading
    if (this.hasResultsFrameTarget) {
      this.resultsFrameTarget.innerHTML = '<div class="p-4 text-gray-500">Searching...</div>'
    }
  }

  hideSpinner() {
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.add('hidden')
    }
  }
}