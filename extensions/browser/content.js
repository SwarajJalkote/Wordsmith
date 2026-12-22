// Wordsmith MV3 browser content script (zero network requests, ignores password fields).
(function () {
  "use strict";

  function isSensitiveField(el) {
    if (!el) return true;
    if (el.tagName === "INPUT") {
      const type = (el.getAttribute("type") || "text").toLowerCase();
      if (type === "password" || type === "hidden") return true;
    }
    const autocomplete = (el.getAttribute("autocomplete") || "").toLowerCase();
    return autocomplete.includes("password") || autocomplete.includes("cc-");
  }

  document.addEventListener("input", (event) => {
    const target = event.target;
    if (!target || isSensitiveField(target)) return;
    // Hook point for wtw-wasm `lint_json(text, JSON.stringify(["general"]))`.
  });
})();
