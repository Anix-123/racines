// Generates PNG app icons (no dependencies).
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

function crc32(buf) {
  let c, table = crc32.table;
  if (!table) {
    table = crc32.table = new Int32Array(256);
    for (let n = 0; n < 256; n++) {
      c = n;
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
      table[n] = c;
    }
  }
  let crc = -1;
  for (let i = 0; i < buf.length; i++) crc = table[(crc ^ buf[i]) & 0xff] ^ (crc >>> 8);
  return (crc ^ -1) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td), 0);
  return Buffer.concat([len, td, crc]);
}

function encodePNG(width, height, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0;
    rgba.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([sig, chunk('IHDR', ihdr), chunk('IDAT', idat), chunk('IEND', Buffer.alloc(0))]);
}

const GREEN = [31, 92, 58], CREAM = [251, 246, 238], GOLD = [224, 165, 38], TERRA = [201, 111, 59], DARK = [20, 63, 40];

function inRoundRect(x, y, x0, y0, x1, y1, r) {
  if (x < x0 || x > x1 || y < y0 || y > y1) return false;
  const cx = Math.max(x0 + r, Math.min(x, x1 - r));
  const cy = Math.max(y0 + r, Math.min(y, y1 - r));
  return (x - cx) ** 2 + (y - cy) ** 2 <= r * r;
}
function distSeg(px, py, ax, ay, bx, by) {
  const dx = bx - ax, dy = by - ay;
  const t = Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)));
  return Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
}
function inCircle(x, y, cx, cy, r) { return (x - cx) ** 2 + (y - cy) ** 2 <= r * r; }

// normalized shape test (u,v in 0..1) -> [r,g,b,a]
function sample(u, v) {
  if (!inRoundRect(u, v, 0, 0, 1, 1, 0.22)) return [0, 0, 0, 0];
  let col = GREEN;
  if (inCircle(u, v, 0.5, 0.53, 0.24)) col = DARK;
  // roots (drawn under trunk)
  const rw = 0.045;
  if (distSeg(u, v, 0.5, 0.62, 0.33, 0.78) < rw) col = CREAM;
  if (distSeg(u, v, 0.5, 0.62, 0.67, 0.78) < rw) col = CREAM;
  if (distSeg(u, v, 0.5, 0.62, 0.5, 0.83) < rw) col = CREAM;
  // trunk
  if (u >= 0.465 && u <= 0.535 && v >= 0.44 && v <= 0.66) col = CREAM;
  // canopy
  if (inCircle(u, v, 0.5, 0.30, 0.115)) col = GOLD;
  if (inCircle(u, v, 0.375, 0.385, 0.085)) col = TERRA;
  if (inCircle(u, v, 0.625, 0.385, 0.085)) col = TERRA;
  if (inCircle(u, v, 0.5, 0.425, 0.10)) col = GOLD;
  return [col[0], col[1], col[2], 255];
}

function render(size) {
  const SS = 3;
  const buf = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
        const u = (x + (sx + 0.5) / SS) / size, v = (y + (sy + 0.5) / SS) / size;
        const c = sample(u, v);
        const af = c[3] / 255;
        r += c[0] * af; g += c[1] * af; b += c[2] * af; a += af;
      }
      const n = SS * SS;
      const i = (y * size + x) * 4;
      buf[i] = Math.round(r / Math.max(a, 1e-6));
      buf[i + 1] = Math.round(g / Math.max(a, 1e-6));
      buf[i + 2] = Math.round(b / Math.max(a, 1e-6));
      buf[i + 3] = Math.round((a / n) * 255);
    }
  }
  return encodePNG(size, size, buf);
}

const dir = path.join(__dirname, '..', 'icons');
for (const size of [192, 512]) {
  fs.writeFileSync(path.join(dir, `icon-${size}.png`), render(size));
  console.log(`icons/icon-${size}.png written`);
}
