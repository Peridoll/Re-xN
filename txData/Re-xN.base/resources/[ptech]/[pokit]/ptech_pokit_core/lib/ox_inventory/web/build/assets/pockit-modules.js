(() => {
  window.pokitInventoryFetch = window.fetch.bind(window);
  const resourceName = window.GetParentResourceName?.();
  const revision = new URL(window.location.href).searchParams.get("windowUi");
  let reportingReady = false;
  let inventoryOpen = false;
  let quickMoveHeld = false;
  let quickMoveReport = Promise.resolve();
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
    if (data?.action === "setupInventory") inventoryOpen = true;
    if (data?.action === "closeInventory") {
      inventoryOpen = false;
      setQuickMoveHeld(false);
    }
    if (data?.action !== "pockitStorage:modules" || (data.revision ?? null) !== revision) return;
    for (const [name, resource] of Object.entries(data.data || {})) {
      if (!["grid", "equipment", "window"].includes(name) || resource !== `ptech_pokit_${name}` || loaded.has(resource)) continue;
      const options = window.pokitStorageUi;
      if (options && !(name === "grid" ? options.grid : options.window)) continue;
      loaded.add(resource);
      const base = `https://cfx-nui-${resource}/web/index`;
      const version = data.revision ? `?v=${encodeURIComponent(data.revision)}` : "";
      let pendingAssets = 2;
      const timeout = window.setTimeout(() => recover("Storage assets timed out"), 7500);
      function recover(error) {
        window.clearTimeout(timeout);
        window.pokitStorageRecover?.(name, error);
      }
      function assetReady() {
        if (--pendingAssets === 0) window.clearTimeout(timeout);
      }
      const style = document.createElement("link");
      style.rel = "stylesheet";
      style.href = `${base}.css${version}`;
      style.addEventListener("error", recover);
      style.addEventListener("load", assetReady);
      document.head.append(style);
      const script = document.createElement("script");
      script.src = `${base}.js${version}`;
      script.addEventListener("error", recover);
      script.addEventListener("load", () => {
        if (name === "grid" && !window.pokitGrid?.layout) recover("Grid did not initialize");
        else assetReady();
      });
      document.body.append(script);
    }
  });
})();
