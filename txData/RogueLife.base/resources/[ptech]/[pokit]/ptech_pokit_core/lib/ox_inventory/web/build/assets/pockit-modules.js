(() => {
  window.pokitInventoryFetch = window.fetch.bind(window);
  const resourceName = window.GetParentResourceName?.();
  let reportingReady = false;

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
