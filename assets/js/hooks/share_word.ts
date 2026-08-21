// Share the current word page. Uses the native share sheet where the browser
// offers one (most phones), and falls back to copying the URL everywhere else.
// The label reverts after a moment so the button does not lie about its state.

export const ShareWord = {
  mounted() {
    const button = (this as any).el as HTMLButtonElement
    const title = button.dataset.title || document.title
    const url = button.dataset.url || window.location.href

    button.addEventListener('click', async () => {
      if (navigator.share) {
        try {
          await navigator.share({ title, url })
          return
        } catch (error) {
          // The user dismissed the sheet, or the browser refused. Fall through
          // to copying rather than leaving the click with no effect.
        }
      }

      try {
        await navigator.clipboard.writeText(url)
        this.flash(button, 'Link copied')
      } catch (error) {
        this.flash(button, 'Copy failed')
      }
    })
  },

  flash(button: HTMLButtonElement, message: string) {
    const label = button.lastChild

    if (!label) {
      return
    }

    const original = label.textContent
    label.textContent = message
    window.setTimeout(() => {
      label.textContent = original
    }, 1500)
  },
}
