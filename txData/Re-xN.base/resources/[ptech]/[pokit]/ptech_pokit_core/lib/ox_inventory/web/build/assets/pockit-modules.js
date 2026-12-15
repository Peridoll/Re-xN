(() => {
  window.pokitInventoryFetch = window.fetch.bind(window);
  const resourceName = window.GetParentResourceName?.();
  let reportingReady = false;
  let inventoryOpen = false;
  let quickMoveHeld = false;
  let quickMoveReport = Promise.resolve();
  let clothingImages = {};

  window.pokitClothingImage = (entry) => {
    if (entry?.name !== "pokit_clothing") return;
    const piece = entry.metadata?.pokitClothing;
    if (piece?.slot === "legs") return clothingImages.pants;
    if (piece?.slot !== "torso" || !Array.isArray(piece.variations)) return;

    let hasInner = false;
    for (const variation of piece.variations) {
      if (variation?.kind !== "component") continue;
      if (variation.id === 11) return;
      if (variation.id === 8) hasInner = true;
    }
    if (hasInner) return clothingImages.inner;
  };

  function setQuickMoveHeld(held) {
    if (!resourceName || quickMoveHeld === held) return;
    quickMoveHeld = held;
    // Deliver press and release in order, even if the game takes a frame to acknowledge them.
    quickMoveReport = quickMoveReport.then(() => window.pokitInventoryFetch(`https://${resourceName}/pockitQuickMoveHeld`, {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=UTF-8" },
      body: JSON.stringify({ held }),
    })).catch(() => {});
  }

  function updateQuickMoveHeld(event) {
    if (inventoryOpen) setQuickMoveHeld(event.ctrlKey);
  }

  window.addEventListener("keydown", updateQuickMoveHeld, true);
  window.addEventListener("keyup", updateQuickMoveHeld, true);
  window.addEventListener("pointermove", updateQuickMoveHeld, true);
  window.addEventListener("pointerdown", updateQuickMoveHeld, true);
  window.addEventListener("blur", () => setQuickMoveHeld(false));

  window.pokitInventoryReady = () => {
    if (!resourceName || reportingReady) return;
    reportingReady = true;
    window.setTimeout(async function reportReady(attempt = 0) {
      try {
        const response = await window.pokitInventoryFetch(`https://${resourceName}/uiLoaded`, {
          method: "POST",
          headers: { "Content-Type": "application/json; charset=UTF-8" },
          body: "{}",
        });
        if (response.ok && await response.json() === 1) return;
      } catch {}
      if (attempt < 29) {
        window.setTimeout(() => reportReady(attempt + 1), 500);
      } else {
        reportingReady = false;
        console.error("Pokit inventory did not acknowledge the NUI startup.");
      }
    }, 0);
  };

  const loaded = new Set();
  window.addEventListener("message", ({ data }) => {
    if (data?.action === "init") clothingImages = data.data?.clothingImages || {};
    if (data?.action === "setupInventory") inventoryOpen = true;
    if (data?.action === "closeInventory") {
      inventoryOpen = false;
      setQuickMoveHeld(false);
    }
    if (data?.action !== "pockitStorage:modules") return;
    for (const [name, resource] of Object.entries(data.data || {})) {
      if (!["grid", "equipment", "window"].includes(name) || resource !== `ptech_pokit_storage_${name}` || loaded.has(resource)) continue;
      loaded.add(resource);
      const base = `https://cfx-nui-${resource}/web/index`;
      const style = document.createElement("link");
      style.rel = "stylesheet";
      style.href = `${base}.css`;
      document.head.append(style);
      const script = document.createElement("script");
      script.src = `${base}.js`;
      document.body.append(script);
    }
  });
})();
