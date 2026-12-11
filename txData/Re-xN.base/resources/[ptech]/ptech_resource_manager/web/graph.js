// Pure model shared by the NUI and the offline checks.
const ResourceMap = (() => {
  const list = value => Array.isArray(value) ? value : [];
  const started = row => row.state === 'started';
  const next = row => !!row.autoStart && !row.skipNext;
  const series = row => row.name.match(/^ptech_([^_]+)_/i)?.[1] || '';
  const own = row => row.name.startsWith('ptech_') || row.folder.split('/').includes('[ptech]');
  const fault = row => !!(row.failed || row.problem || row.cycle || row.missing || row.state === 'missing');
  const size = 164;
  const step = 244;
  const pitch = 192;

  function index(rows) {
    const map = new Map(rows.map(row => [row.name, {
      ...row, folder: row.folder || '', dependencies: list(row.dependencies), dependents: []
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

  function view(map, filters, mode, focus, selected, groups, folded) {
    function family(name) {
      return new Set([...closure(map, [name], 'dependencies'), ...closure(map, [name], 'dependents')]);
    }
    const scope = focus ? family(focus) : new Set(map.keys());
    const related = selected ? family(selected) : new Set();
    const hits = new Set([...scope].filter(key => match(map.get(key), filters)));
    const shown = mode === 'fade' ? scope : mode === 'deps' ? closure(map, hits, 'dependencies') : hits;
    const owners = new Map(), nodes = new Map();
    const expanded = focus || Object.values(filters).some(Boolean);
    // A resource appears once. Folded custom groups take precedence over folders.
    for (const group of groups) {
      if (expanded || !folded.has(group.id)) continue;
      const members = group.members.filter(k => !owners.has(k));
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
})();
if (typeof module !== 'undefined') module.exports = ResourceMap;
