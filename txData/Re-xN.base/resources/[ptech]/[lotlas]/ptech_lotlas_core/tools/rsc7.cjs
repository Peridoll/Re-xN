'use strict';

const { inflateRawSync, deflateRawSync } = require('node:zlib');

function pageSize(flags) {
  const fields = [[27, 1], [26, 1], [25, 1], [24, 1], [17, 127], [11, 63], [7, 15], [5, 3], [4, 1]];
  const pages = fields.reduce((sum, [shift, mask], index) => sum + (((flags >>> shift) & mask) << index), 0);
  return (0x200 << (flags & 15)) * pages;
}

function unpack(file, version) {
  if (file.toString('ascii', 0, 4) !== 'RSC7' || file.readUInt32LE(4) !== version) {
    throw new Error('Unsupported RSC7 resource');
  }
  const systemSize = pageSize(file.readUInt32LE(8));
  const graphicsSize = pageSize(file.readUInt32LE(12));
  const data = inflateRawSync(file.subarray(16), { maxOutputLength: systemSize + graphicsSize });
  if (data.length !== systemSize + graphicsSize) throw new Error('Invalid RSC7 size');
  return { data, systemSize };
}

function systemPointer(data, field, length, limit) {
  const offset = data.readUInt32LE(field) - 0x50000000;
  if (data.readUInt32LE(field + 4) || offset < 0 || offset + length > limit) {
    throw new Error('Invalid RSC7 system pointer');
  }
  return offset;
}

function collisionTriangles(file) {
  const { data, systemSize } = unpack(file, 43);
  if (data[0x10] !== 10) throw new Error('Expected a composite collision bound');
  const float3 = offset => [0, 4, 8].map(axis => data.readFloatLE(offset + axis));
  const count = data.readUInt16LE(0xa0);
  const children = systemPointer(data, 0x70, count * 8, systemSize);
  const matrices = systemPointer(data, 0x78, count * 64, systemSize);
  const triangles = [];

  for (let index = 0; index < count; index++) {
    const child = systemPointer(data, children + index * 8, 0x130, systemSize);
    if (data[child + 0x10] !== 8) throw new Error('Expected a collision mesh');
    const scale = float3(child + 0x90);
    const center = float3(child + 0xa0);
    const vertexCount = data.readUInt32LE(child + 0xd0);
    const polygonCount = data.readUInt32LE(child + 0xd4);
    const vertices = systemPointer(data, child + 0xb0, vertexCount * 6, systemSize);
    const polygons = systemPointer(data, child + 0x88, polygonCount * 16, systemSize);
    const matrix = matrices + index * 64;
    const [axisX, axisY, axisZ, position] = [0, 16, 32, 48].map(offset => float3(matrix + offset));
    const points = Array.from({ length: vertexCount }, (_, vertex) => {
      const [x, y, z] = scale.map((value, axis) => center[axis] + value * data.readInt16LE(vertices + vertex * 6 + axis * 2));
      return position.map((value, axis) => value + axisX[axis] * x + axisY[axis] * y + axisZ[axis] * z);
    });

    for (let index = 0; index < polygonCount; index++) {
      const polygon = polygons + index * 16;
      if (data[polygon] & 7) continue;
      const pointsForTriangle = [4, 6, 8].map(offset => points[data.readUInt16LE(polygon + offset) & 0x7fff]);
      if (pointsForTriangle.some(point => !point)) throw new Error('Invalid collision triangle');
      triangles.push(pointsForTriangle);
    }
  }
  return triangles;
}

function openTile(file) {
  const { data, systemSize } = unpack(file, 13);
  if (data.readUInt16LE(0x38) !== 1) throw new Error('Expected a single texture dictionary');
  const list = systemPointer(data, 0x30, 8, systemSize);
  const texture = systemPointer(data, list, 0x90, systemSize);
  const width = data.readUInt16LE(texture + 0x50);
  const height = data.readUInt16LE(texture + 0x52);
  const format = data.toString('ascii', texture + 0x58, texture + 0x5c);
  const blockBytes = { DXT1: 8, DXT5: 16 }[format];
  const offset = systemSize + data.readUInt32LE(texture + 0x70) - 0x60000000;
  if (!blockBytes || width < 4 || height < 4 || width % 4 || height % 4 ||
      data[texture + 0x5d] !== 1 || data.readUInt32LE(texture + 0x74) ||
      offset < systemSize || offset + (width * height / 16) * blockBytes > data.length) {
    throw new Error('Expected a single-mip Legacy Postal texture');
  }

  function blockOffset(x, y) {
    return offset + (Math.floor(y / 4) * (width / 4) + Math.floor(x / 4)) * blockBytes;
  }

  return {
    file, data, width, height, blockBytes, offset, blockOffset,
    pack: () => Buffer.concat([file.subarray(0, 16), deflateRawSync(data, { level: 9 })]),
  };
}

function unpack565(value) {
  const red = value >> 11;
  const green = (value >> 5) & 63;
  const blue = value & 31;
  return [(red << 3) | (red >> 2), (green << 2) | (green >> 4), (blue << 3) | (blue >> 2), 255];
}

function pack565([r, g, b]) {
  return (Math.round(r * 31 / 255) << 11) | (Math.round(g * 63 / 255) << 5) | Math.round(b * 31 / 255);
}

function palette(first, last, transparent) {
  const a = unpack565(first);
  const b = unpack565(last);
  const mix = (weight, denominator) => a.map((value, axis) => Math.floor((value * weight + b[axis] * (denominator - weight)) / denominator));
  return transparent ? [a, b, mix(1, 2), [0, 0, 0, 0]] : [a, b, mix(2, 3), mix(1, 3)];
}

function alphaPalette(a, b) {
  const steps = a > b ? 7 : 5;
  const values = [a, b];
  for (let i = 1; i < steps; i++) values.push(Math.floor(((steps - i) * a + i * b) / steps));
  if (a <= b) values.push(0, 255);
  return values;
}

function readBlock(tile, offset) {
  const { data, blockBytes } = tile;
  const color = offset + blockBytes - 8;
  const first = data.readUInt16LE(color);
  const last = data.readUInt16LE(color + 2);
  const colors = palette(first, last, blockBytes === 8 && first <= last);
  const selectors = data.readUInt32LE(color + 4);
  const alphas = alphaPalette(data[offset], data[offset + 1]);
  const alphaSelectors = data.readUIntLE(offset + 2, 6);
  return Array.from({ length: 16 }, (_, i) => {
    const pixel = colors[(selectors >>> (i * 2)) & 3].slice();
    if (blockBytes === 16) pixel[3] = alphas[Math.floor(alphaSelectors / 2 ** (i * 3)) & 7];
    return pixel;
  });
}

function nearest(values, distance) {
  let best = 0;
  for (let index = 1; index < values.length; index++) {
    if (distance(values[index]) < distance(values[best])) best = index;
  }
  return best;
}

function writeBlock(tile, offset, pixels) {
  const { data, blockBytes } = tile;
  const transparent = blockBytes === 8 && pixels.some(pixel => pixel[3] < 128);
  const opaque = transparent ? pixels.filter(pixel => pixel[3] >= 128) : pixels;
  let first = pack565(opaque[0]);
  let last = first;
  let farthest = -1;
  const colorError = (a, b) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;
  for (let a = 0; a < opaque.length; a++) {
    for (let b = a; b < opaque.length; b++) {
      const distance = colorError(opaque[a], opaque[b]);
      if (distance <= farthest) continue;
      farthest = distance;
      first = pack565(opaque[a]);
      last = pack565(opaque[b]);
    }
  }
  if (transparent ? first > last : first < last) [first, last] = [last, first];
  if (!transparent && blockBytes === 8 && first === last) {
    if (first < 65535) first++;
    else last--;
  }
  const colors = palette(first, last, transparent);
  let selectors = 0;
  for (let i = 0; i < pixels.length; i++) {
    const pixel = pixels[i];
    const index = transparent && pixel[3] < 128 ? 3 :
      nearest(transparent ? colors.slice(0, 3) : colors, color => colorError(pixel, color));
    selectors += index * 2 ** (i * 2);
  }
  const colorOffset = offset + blockBytes - 8;
  data.writeUInt16LE(first, colorOffset);
  data.writeUInt16LE(last, colorOffset + 2);
  data.writeUInt32LE(selectors, colorOffset + 4);
  if (blockBytes === 16) {
    const opacities = pixels.map(pixel => pixel[3]);
    const high = Math.max(...opacities);
    const low = Math.min(...opacities);
    const values = alphaPalette(high, low);
    const alphaSelectors = opacities.reduce((sum, alpha, i) => sum + nearest(values, value => Math.abs(alpha - value)) * 2 ** (i * 3), 0);
    data[offset] = high;
    data[offset + 1] = low;
    data.writeUIntLE(alphaSelectors, offset + 2, 6);
  }
}

module.exports = { collisionTriangles, openTile, readBlock, writeBlock };
