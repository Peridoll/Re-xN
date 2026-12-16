let clothingImages = {};
const pageUrl = new URL(window.location.href);
const revision = pageUrl.searchParams.get('windowUi');
const fallback = pageUrl.searchParams.get('storageFallback');
let recoveryRequested = false;

window.addEventListener('keydown', event => {
  if (event.key !== ' ' || event.isComposing) return;

  const target = event.target;
  if (target?.isContentEditable || target?.closest?.('input, textarea, select, button, summary')) return;
  event.preventDefault();
});

function changePage(nextRevision, mode) {
  const next = new URL(pageUrl);
  next.searchParams.set('windowUi', nextRevision);
  if (mode === 'grid' || mode === 'stock') next.searchParams.set('storageFallback', mode);
  else next.searchParams.delete('storageFallback');
  window.location.replace(next);
}

window.pokitStorageRecover = async (failedModule, error) => {
  if (recoveryRequested || fallback === 'stock' || typeof GetParentResourceName !== 'function') return;
  recoveryRequested = true;
  console.error('Pokit inventory UI could not load', failedModule, error);
  const mode = failedModule === 'grid' && window.pokitStorageUi?.window && fallback !== 'grid' ? 'grid' : 'stock';
  try {
    const response = await fetch('https://' + GetParentResourceName() + '/inventoryUiFallback', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify({ revision, fallback: mode }),
    });
    if (!response.ok || await response.json() !== true) recoveryRequested = false;
  } catch (error) {
    recoveryRequested = false;
    console.error('Pokit inventory UI recovery failed', error);
  }
};

window.addEventListener('message', ({ data }) => {
  if (data?.action === 'init') clothingImages = data.data?.clothingImages || {};
  if (data?.action === 'pockitStorage:reloadUi' && typeof data.revision === 'string' && data.revision !== revision) {
    changePage(data.revision, data.fallback);
  }
});

window.pokitClothingImage = entry => {
  if (entry?.name !== 'pokit_clothing') return;
  const piece = entry.metadata?.pokitClothing;
  if (piece?.slot === 'legs') return clothingImages.pants;
  if (piece?.slot !== 'torso' || !Array.isArray(piece.variations)) return;

  let hasInner = false;
  for (const variation of piece.variations) {
    if (variation?.kind !== 'component') continue;
    if (variation.id === 11) return;
    if (variation.id === 8) hasInner = true;
  }
  if (hasInner) return clothingImages.inner;
};

window.pokitWeaponAmmo = (entry, definitions) => {
  const definition = definitions[entry?.name];
  if (!definition) return;

  const metadata = entry.metadata ?? {};
  const lowGradeCapacity = definition.lowGradeMagazineCapacity;
  const profile = lowGradeCapacity ? definitions[metadata.weapon]?.ammoCapacities : definition.ammoCapacities;
  if (!profile && !lowGradeCapacity) return;
  const rounds = metadata.ammo ?? 0;
  if (!Number.isInteger(rounds) || rounds < 0) return;

  const variant = metadata.pockitMagazine?.variant;
  let capacity = profile?.standard ?? lowGradeCapacity;
  if (metadata.specialAmmo) {
    capacity = profile?.special?.[metadata.specialAmmo] ?? lowGradeCapacity;
  } else if (!lowGradeCapacity && variant) {
    if (variant !== 'standard') capacity = profile.components?.[variant];
  } else if (!lowGradeCapacity && Array.isArray(metadata.components)) {
    for (const component of metadata.components) {
      const componentCapacity = profile.components?.[component];
      if (componentCapacity === undefined && !definitions[component]?.magazineComponent) continue;
      capacity = componentCapacity;
      break;
    }
  }

  if (Number.isInteger(capacity) && capacity > 0) return `${rounds}/${capacity}`;
};

async function getStorageOptions() {
  if (typeof GetParentResourceName !== 'function') return { grid: false, window: false };

  const resource = GetParentResourceName();
  for (let attempt = 0; attempt < 30; attempt++) {
    try {
      const response = await fetch(`https://${resource}/inventoryUiOptions`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({ revision }),
        signal: AbortSignal.timeout(500),
      });
      if (response.ok) {
        const options = await response.json();
        if (typeof options?.revision === 'string' && options.revision !== revision) {
          changePage(options.revision, options.fallback);
          return;
        }
        if (typeof options?.grid === 'boolean' && typeof options?.window === 'boolean') return options;
      }
    } catch (error) {
      if (attempt === 29) throw error;
    }
    await new Promise(resolve => setTimeout(resolve, 500));
  }
  throw new Error('Inventory did not provide its UI configuration');
}

async function loadInventory() {
  const options = await getStorageOptions();
  if (!options) return;
  if (fallback === 'grid' || fallback === 'stock') options.grid = false;
  if (fallback === 'stock') options.window = false;
  const extended = options.grid || options.window;
  window.pokitStorageUi = options;

  if (options.magazine) {
    const base = 'https://cfx-nui-ptech_aimrk_magazine/web/reload';
    const magazineStyle = document.createElement('link');
    magazineStyle.rel = 'stylesheet';
    magazineStyle.href = base + '.css';
    document.head.append(magazineStyle);
    const magazineScript = document.createElement('script');
    magazineScript.src = base + '.js';
    document.head.append(magazineScript);
  }

  const style = document.createElement('link');
  style.rel = 'stylesheet';
  style.href = new URL(extended ? './index.css' : './index.stock.css', import.meta.url);
  if (extended) style.addEventListener('error', event => window.pokitStorageRecover('core', event));
  document.head.prepend(style);

  if (extended) {
    await import('./pockit-modules.js');
    await import('./index.js');
  } else {
    await import('./index.stock.js');
  }
}

loadInventory().catch(error => {
  if (fallback === 'stock') console.error('Standard inventory UI failed to initialize', error);
  else window.pokitStorageRecover('core', error);
});
