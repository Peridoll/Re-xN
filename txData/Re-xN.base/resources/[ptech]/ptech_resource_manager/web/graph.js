// Pure model shared by the NUI and the offline checks.
const ResourceMap = (() => {
  const list = value => Array.isArray(value) ? value : [];
  const started = row => row.state === 'started';
  const next = row => !!row.autoStart && !row.skipNext;
  const series = row => row.name.match(/^ptech_([^_]+)_/i)?.[1] || '';
  const own = row => row.name.startsWith('ptech_') || row.folder.split('/').includes('[ptech]');
  const fault = row => !!(row.failed || row.problem || row.cycle || row.missing || row.state === 'missing');
<<<<<<< HEAD
  const shelf = Object.freeze({
    columns: 8, bookWidth: 130, bookHeight: 170,
    stepX: 148, stepY: 214, left: 26, top: 22
  });

  function index(rows) {
    const map = new Map(rows.map(row => [row.name, {
      ...row, folder: String(row.folder || '').replaceAll('\\', '/').split('/').filter(Boolean).join('/'),
      dependencies: list(row.dependencies), dependents: []
=======
  const size = 164;
  const step = 244;
  const pitch = 192;

  function index(rows) {
    const map = new Map(rows.map(row => [row.name, {
      ...row, folder: row.folder || '', dependencies: list(row.dependencies), dependents: []
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
    }]));
    const visited = new Set(), stack = new Map();
    function inspect(row) {
      if (stack.has(row.name)) {
        for (const name of [...stack.keys()].slice(stack.get(row.name))) map.get(name).cycle = true;
        return;
      }
      if (visited.has(row.name)) return;
      visited.add(row.name);
      stack.set(row.name, stack.size);
      for (const name of row.dependencies) {
        const dep = map.get(name);
        if (!dep) row.missing = true;
        else {
          dep.dependents.push(row.name);
          inspect(dep);
          if (dep.missing) row.missing = true;
        }
      }
      stack.delete(row.name);
    }
    map.forEach(inspect);
    return map;
  }

  function closure(map, seeds, direction) {
    const seen = new Set(seeds);
    for (const key of seen) {
      for (const name of map.get(key)?.[direction] || []) if (map.has(name)) seen.add(name);
    }
    return seen;
  }

  function match(row, f) {
    const query = (f.search || '').trim().toLowerCase().split(/\s+/);
    const text = [row.name, row.description, row.author].join(' ').toLowerCase();
    return query.every(q => text.includes(q))
      && (!f.owner || own(row) === (f.owner === 'own'))
      && (!f.folder || row.folder === f.folder || row.folder.startsWith(f.folder + '/'))
      && (!f.series || series(row) === f.series)
      && (!f.state || (f.state === 'failed' ? fault(row) : f.state === 'started' ? started(row)
        : ['stopped', 'uninitialized'].includes(row.state)))
      && (!f.next || next(row) === (f.next === 'on'))
      && (!f.lock || !!row.locked === (f.lock === 'on'))
      && (!f.deps || (f.deps === 'missing' ? row.missing : !!row.dependencies.length === (f.deps === 'yes')));
  }

  function groups(map, custom) {
    const groups = [], folders = new Map();
    for (const group of custom) {
      const members = group.members.filter(name => map.has(name));
      if (members.length) groups.push({ ...group, members, custom: true });
    }
    for (const row of map.values()) {
      if (!row.folder) continue;
      const parts = row.folder.split('/');
      parts.forEach((_, i) => {
        const folder = parts.slice(0, i + 1).join('/');
        if (!folders.has(folder)) folders.set(folder, []);
        folders.get(folder).push(row.name);
      });
    }
    for (const [folder, members] of [...folders].sort(([a], [b]) => a.localeCompare(b))) {
      if (members.length > 1) groups.push({
        id: 'folder:' + folder, title: folder.split('/').pop(), folder, members, color: '#9e98ff'
      });
    }
    return groups;
  }

<<<<<<< HEAD
  function folderContains(folder, candidate) {
    return folder === null || candidate === folder || (folder !== '' && candidate.startsWith(folder + '/'));
  }

  function family(map, name) {
    return new Set([...closure(map, [name], 'dependencies'), ...closure(map, [name], 'dependents')]);
  }

  function catalog(map, filters, focus, folder = null) {
    const related = focus ? family(map, focus) : null;
    const rows = [], scope = new Set();
    for (const row of map.values()) {
      if (related ? !related.has(row.name) : !folderContains(folder, row.folder)) continue;
      scope.add(row.name);
      if (match(row, filters)) rows.push(row);
    }
    return { rows, scope };
  }

  function view(map, filters, mode, focus, selected, groups, folded, folder = null) {
    const { rows, scope } = catalog(map, filters, focus, folder);
    const related = selected ? family(map, selected) : new Set();
    const hits = new Set(rows.map(row => row.name));
    const shown = mode === 'fade' ? scope : new Set(hits);
    if (mode === 'deps') {
      const dependencies = closure(map, hits, 'dependencies');
      for (const name of dependencies) if (scope.has(name)) shown.add(name);
    }
=======
  function view(map, filters, mode, focus, selected, groups, folded) {
    function family(name) {
      return new Set([...closure(map, [name], 'dependencies'), ...closure(map, [name], 'dependents')]);
    }
    const scope = focus ? family(focus) : new Set(map.keys());
    const related = selected ? family(selected) : new Set();
    const hits = new Set([...scope].filter(key => match(map.get(key), filters)));
    const shown = mode === 'fade' ? scope : mode === 'deps' ? closure(map, hits, 'dependencies') : hits;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
    const owners = new Map(), nodes = new Map();
    const expanded = focus || Object.values(filters).some(Boolean);
    // A resource appears once. Folded custom groups take precedence over folders.
    for (const group of groups) {
      if (expanded || !folded.has(group.id)) continue;
<<<<<<< HEAD
      if (folder !== null && group.folder != null && folderContains(group.folder, folder)) continue;
      const members = group.members.filter(k => shown.has(k) && !owners.has(k));
=======
      const members = group.members.filter(k => !owners.has(k));
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
      for (const key of members) owners.set(key, group.id);
      if (members.length) nodes.set(group.id, { id: group.id, members, group: { ...group, members } });
    }
    for (const key of shown) {
      if (!owners.has(key)) {
        nodes.set(key, { id: key, members: [key] });
        owners.set(key, key);
      }
    }
    for (const node of nodes.values()) {
      node.related = node.members.some(key => related.has(key));
      node.highlight = node.members.some(key => hits.has(key));
      node.deps = new Set();
      node.children = new Set();
    }
    for (const [name, id] of owners) {
      for (const dep of map.get(name).dependencies) {
        const other = owners.get(dep);
        if (!other || other === id) continue;
        nodes.get(id).deps.add(other);
        nodes.get(other).children.add(id);
      }
    }
    return { nodes, hits, scope };
  }

<<<<<<< HEAD
  function position(slot) {
    return {
      slot,
      x: shelf.left + slot % shelf.columns * shelf.stepX,
      y: shelf.top + Math.floor(slot / shelf.columns) * shelf.stepY
    };
  }

  function shelfRows(count) {
    return Math.ceil(count / shelf.columns) + 1;
  }

  function slotAt(x, y, rows) {
    const column = Math.floor((x - shelf.left + 9) / shelf.stepX);
    const row = Math.floor((y - shelf.top + 16) / shelf.stepY);
    if (column < 0 || column >= shelf.columns || row < 0 || row >= rows) return -1;
    return row * shelf.columns + column;
  }

  // Put prerequisites before their consumers, then fill each shelf from left to right.
  function layout(nodes, saved = {}) {
    const positions = new Map(), occupied = new Set();
    const capacity = shelfRows(nodes.size) * shelf.columns;
    const incoming = new Map([...nodes].map(([id, node]) => [id, node.deps.size]));
    const ready = [...nodes.values()].filter(node => !incoming.get(node.id) && node.children.size)
      .sort((a, b) => b.children.size - a.children.size).map(node => node.id);
    const ordered = new Set();
    for (const id of ready) {
      ordered.add(id);
      for (const child of nodes.get(id).children) {
        const count = incoming.get(child) - 1;
        incoming.set(child, count);
        if (count === 0) ready.push(child);
      }
    }
    // Add isolated books and any remaining nodes from cycles or folded groups.
    for (const id of nodes.keys()) ordered.add(id);

    for (const id of ordered) {
      const slot = Object.hasOwn(saved, id) ? saved[id] : null;
      if (!Number.isInteger(slot) || slot < 0 || slot >= capacity || occupied.has(slot)) continue;
      positions.set(id, position(slot));
      occupied.add(slot);
    }
    let free = 0;
    for (const id of ordered) {
      if (positions.has(id)) continue;
      while (occupied.has(free)) free++;
      positions.set(id, position(free));
      occupied.add(free);
    }
    return positions;
  }

  function moveBook(positions, saved, id, slot) {
    const from = positions.get(id)?.slot;
    if (!Number.isInteger(from) || !Number.isInteger(slot) || slot < 0 ||
        slot >= shelfRows(positions.size) * shelf.columns || slot === from) return null;

    const nextSlots = new Map(Object.entries(saved || {}));
    const occupant = [...positions].find(([, p]) => p.slot === slot)?.[0];
    for (const [name, pinned] of nextSlots) {
      if (pinned === slot || pinned === from) nextSlots.delete(name);
    }
    if (occupant) nextSlots.set(occupant, from);
    nextSlots.set(id, slot);
    return Object.fromEntries(nextSlots);
  }

  return { list, started, next, own, fault, series, index, view, groups, layout, shelf, shelfRows, position, slotAt, moveBook, folderContains, catalog };
=======
  // Lay out connected components separately. Put isolated resources in a compact grid.
  function layout(nodes, saved = {}) {
    const todo = new Set(nodes.keys()), single = [], positions = new Map();
    let top = 0;
    function place(id, x, y) {
      const p = Object.hasOwn(saved, id) && saved[id];
      positions.set(id, Number.isFinite(p?.x) && Number.isFinite(p?.y) ? p : { x, y });
    }
    for (const id of todo) {
      const component = new Set([id]);
      for (const key of component) {
        const n = nodes.get(key);
        todo.delete(key);
        for (const next of [...n.deps, ...n.children]) component.add(next);
      }
      if (component.size === 1) { single.push(id); continue; }
      const levels = new Map(), visiting = new Set(), layers = [];
      function depth(key) {
        if (levels.has(key)) return levels.get(key);
        if (visiting.has(key)) return -1;
        visiting.add(key);
        let d = 0;
        for (const dep of nodes.get(key).deps) d = Math.max(d, depth(dep) + 1);
        visiting.delete(key);
        levels.set(key, d);
        return d;
      }
      for (const key of component) (layers[depth(key)] ||= []).push(key);
      const height = Math.max(...layers.map(layer => layer.length));
      layers.forEach((layer, col) => {
        layer.forEach((key, i) => place(key, col * step, top + ((height - layer.length) / 2 + i) * pitch));
      });
      top += height * pitch + 44;
    }
    single.forEach((key, i) => place(key, i % 5 * pitch, top + Math.floor(i / 5) * pitch));
    return positions;
  }
  return { list, started, next, own, fault, series, size, index, view, groups, layout };
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
})();
if (typeof module !== 'undefined') module.exports = ResourceMap;
