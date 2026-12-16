(() => {
  const root = document.documentElement;
  const applied = new Set();
  const propertyName = /^--ptech-theme-[a-z][a-z0-9-]*$/;
  let receivedUpdate = false;

  function apply(variables) {
    const next = new Map();
    for (const [property, value] of Object.entries(variables || {})) {
      if (propertyName.test(property) && typeof value === 'string') next.set(property, value);
    }
    for (const property of applied) {
      if (!next.has(property)) root.style.removeProperty(property);
    }
    applied.clear();
    for (const [property, value] of next) {
      root.style.setProperty(property, value);
      applied.add(property);
    }
    root.toggleAttribute('data-ptech-themed', applied.size > 0);
  }

  window.addEventListener('message', ({ data }) => {
    if (data?.action !== 'ptechThemeChanged') return;
    receivedUpdate = true;
    apply(data.variables);
  });

  if (typeof GetParentResourceName === 'function') {
    fetch('https://' + GetParentResourceName() + '/ptechThemeReady', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
    }).then(response => response.json()).then(({ variables }) => {
      if (!receivedUpdate) apply(variables);
    }).catch(() => {});
  }
})();
