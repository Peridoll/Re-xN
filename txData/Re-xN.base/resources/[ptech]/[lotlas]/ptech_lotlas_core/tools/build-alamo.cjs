'use strict';

const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { crc32, deflateSync } = require('node:zlib');
const { collisionTriangles, openTile, readBlock, writeBlock } = require('./rsc7.cjs');

const resources = path.resolve(__dirname, '../../../..');
const island = path.join(resources, '[assets]', 'rex_villa_island_alamo', 'stream');
const tileNorth = 8400;
const tileWest = 360;
const tileWorldSize = 4500;
const waterHeight = 30;
const samples = 3;
// Colors sampled from the stock Postal artwork near Grapeseed and the Alamo shore.
const shore = [181, 215, 90];
const inland = [148, 190, 82];
const building = [123, 138, 115];
const trail = [181, 121, 66];
const pier = [173, 215, 99];
const terrain = { color: shore, upperBand: { elevation: 35, color: inland } };
const layers = [
  { file: 'rocher', ...terrain },
  { file: 'site', ...terrain },
  { file: 'house', color: building },
  { file: 'pont', color: trail },
  { file: 'ponton', color: pier },
].map(layer => ({
  ...layer,
  triangles: collisionTriangles(fs.readFileSync(path.join(island, 'rex_ia_' + layer.file + '_col.ybn'))),
}));

function rasterize(tile) {
  const scale = tile.width / tileWorldSize;
  const project = ([east, north, elevation]) => [(east - tileWest) * scale, (tileNorth - north) * scale, elevation];
  const points = layers.flatMap(layer => layer.triangles.flatMap(triangle => triangle.map(project)));
  const bounds = [0, 1].map(axis => points.reduce(([low, high], point) =>
    [Math.min(low, point[axis]), Math.max(high, point[axis])], [Infinity, -Infinity]));
  const [[left, right], [top, bottom]] = bounds.map(([low, high]) => [
    Math.floor(low / 4) * 4, Math.ceil(high / 4) * 4,
  ]);
  assert(left >= 0 && top >= 0 && right <= tile.width && bottom <= tile.height, 'Island crosses the Postal tile boundary');
  const sampleWidth = (right - left) * samples;
  const sampleHeight = (bottom - top) * samples;
  const surface = new Float32Array(sampleWidth * sampleHeight).fill(waterHeight);
  const visibleLayer = new Uint8Array(surface.length);
  const edge = (a, b, x, y) => (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]);

  for (const [layerIndex, layer] of layers.entries()) {
    for (const triangle of layer.triangles) {
      if (triangle.every(point => point[2] <= waterHeight)) continue;
      const [a, b, c] = triangle.map(project);
      const area = edge(a, b, c[0], c[1]);
      if (Math.abs(area) < 1e-6) continue;
      const x0 = Math.floor((Math.min(a[0], b[0], c[0]) - left) * samples);
      const x1 = Math.min(sampleWidth - 1, Math.floor((Math.max(a[0], b[0], c[0]) - left) * samples));
      const y0 = Math.floor((Math.min(a[1], b[1], c[1]) - top) * samples);
      const y1 = Math.min(sampleHeight - 1, Math.floor((Math.max(a[1], b[1], c[1]) - top) * samples));
      for (let sy = y0; sy <= y1; sy++) {
        for (let sx = x0; sx <= x1; sx++) {
          const x = left + (sx + 0.5) / samples;
          const y = top + (sy + 0.5) / samples;
          const u = edge(b, c, x, y) / area;
          const v = edge(c, a, x, y) / area;
          const w = 1 - u - v;
          if (u < 0 || v < 0 || w < 0) continue;
          const height = u * a[2] + v * b[2] + w * c[2];
          const index = sy * sampleWidth + sx;
          if (height <= surface[index]) continue;
          surface[index] = height;
          visibleLayer[index] = layerIndex + 1;
        }
      }
    }
  }

  function overlay(x, y) {
    const start = ((y - top) * sampleWidth + x - left) * samples;
    const sum = [0, 0, 0];
    let hits = 0;
    for (let row = 0; row < samples; row++) {
      for (let column = 0; column < samples; column++) {
        const index = start + row * sampleWidth + column;
        const layer = layers[visibleLayer[index] - 1];
        if (!layer) continue;
        const color = layer.upperBand && surface[index] >= layer.upperBand.elevation ? layer.upperBand.color : layer.color;
        for (let axis = 0; axis < 3; axis++) sum[axis] += color[axis];
        hits++;
      }
    }
    return hits ? { rgb: sum.map(value => value / hits), coverage: hits / samples ** 2 } : null;
  }
  const [villaX, villaY] = project([1650, 4310, 30]);
  assert(overlay(Math.floor(villaX), Math.floor(villaY))?.coverage > 0.5, 'The villa position is missing from the projected map');
  return { left, right, top, bottom, overlay };
}

function applyOverlay(tile, mask) {
  const changed = new Set();
  for (let y = mask.top; y < mask.bottom; y += 4) {
    for (let x = mask.left; x < mask.right; x += 4) {
      const offset = tile.blockOffset(x, y);
      const pixels = readBlock(tile, offset);
      let affected = false;
      for (let index = 0; index < 16; index++) {
        const coverage = mask.overlay(x + (index % 4), y + Math.floor(index / 4));
        if (!coverage) continue;
        const pixel = pixels[index];
        const weight = coverage.coverage;
        pixels[index] = coverage.rgb.map((value, axis) => pixel[axis] * (1 - weight) + value * weight)
          .concat(Math.round(pixel[3] * (1 - weight) + 255 * weight));
        affected = true;
      }
      if (!affected) continue;
      writeBlock(tile, offset, pixels);
      changed.add(offset);
    }
  }
  assert(changed.size > 100, 'Too little of the visible island was changed');
  return changed;
}

function pngChunk(type, data) {
  const payload = Buffer.concat([Buffer.from(type), data]);
  const chunk = Buffer.alloc(8 + payload.length);
  chunk.writeUInt32BE(data.length);
  payload.copy(chunk, 4);
  chunk.writeUInt32BE(crc32(payload), 4 + payload.length);
  return chunk;
}

function preview(before, after, mask) {
  const border = 96;
  const left = Math.max(0, mask.left - border);
  const top = Math.max(0, mask.top - border);
  const panelWidth = Math.min(before.width, mask.right + border) - left;
  const height = Math.min(before.height, mask.bottom + border) - top;
  const divider = 12;
  const width = panelWidth * 2 + divider;
  const stride = width * 3 + 1;
  const rows = Buffer.alloc(stride * height);
  for (const [side, tile] of [before, after].entries()) {
    const blockCache = new Map();
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < panelWidth; x++) {
        const tileX = x + left;
        const tileY = y + top;
        const offset = tile.blockOffset(tileX, tileY);
        if (!blockCache.has(offset)) blockCache.set(offset, readBlock(tile, offset));
        const pixel = blockCache.get(offset)[(tileY % 4) * 4 + tileX % 4];
        const out = y * stride + 1 + (x + side * (panelWidth + divider)) * 3;
        for (let axis = 0; axis < 3; axis++) rows[out + axis] = Math.round(pixel[axis] * pixel[3] / 255);
      }
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 2;
  return Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    pngChunk('IHDR', header), pngChunk('IDAT', deflateSync(rows)), pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

function build(source, output) {
  if (!source || !output || path.resolve(source) === path.resolve(output)) {
    throw new Error('Usage: node build-alamo.cjs <original-stream-directory> <output-directory>');
  }
  fs.mkdirSync(output, { recursive: true });
  let mask;
  for (const name of ['minimap_0_1.ytd', 'minimap_sea_0_1.ytd']) {
    const file = fs.readFileSync(path.join(source, name));
    const before = openTile(file);
    const tile = openTile(file);
    assert(tile.width === 3072 && tile.height === 3072, 'Unexpected dimensions for the Re:xN Postal tiles');
    mask ??= rasterize(tile);
    const changed = applyOverlay(tile, mask);
    const packed = tile.pack();
    const verified = openTile(packed);
    assert(verified.data.equals(tile.data), 'Embedded texture did not round-trip');
    assert(verified.data.subarray(0, tile.offset).equals(before.data.subarray(0, tile.offset)), 'Unexpected texture metadata change');
    let actualChanges = 0;
    for (let offset = tile.offset; offset < tile.data.length; offset += tile.blockBytes) {
      if (tile.data.subarray(offset, offset + tile.blockBytes).equals(before.data.subarray(offset, offset + tile.blockBytes))) continue;
      assert(changed.has(offset), 'Unexpected change outside the projected area');
      actualChanges++;
    }
    assert(actualChanges > 100, 'Round-trip did not retain the overlay');
    fs.writeFileSync(path.join(output, name), packed);
    if (tile.blockBytes === 16) fs.writeFileSync(path.join(output, 'lotlas-alamo-preview.png'), preview(before, verified, mask));
    console.log(name + ': ' + actualChanges + ' blocks updated; pixels [' + [mask.left, mask.top, mask.right, mask.bottom].join(', ') + ']');
  }
}

build(process.argv[2], process.argv[3]);
