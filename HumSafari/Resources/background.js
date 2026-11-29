// Relays video state from pages to Hum, and Hum's commands back to the page.
browser.runtime.onMessage.addListener((message, sender) => {
  if (!message || message.type !== "state") return;
  return browser.runtime.sendNativeMessage("application.id", message.state)
    .then(reply => reply || {})
    .catch(() => ({}));
});
