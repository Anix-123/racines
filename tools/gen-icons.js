// Generates PNG app icons (no dependencies).
// Design matches icons/icon.svg: green rounded square, soft halo, tree with gold/terracotta canopy, cream trunk and roots.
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

const GREEN = [31, 92, 58], CREAM = [251, 246, 238], GOLD = [224, 165, 38], TERRA = [201, 111, 59];
const HALO = [57, 111, 80]; // cream at 12% over green, as in the SVG

function inRoundRect(x, y, x0, y0, x1, y1, r) {
  if (x < x0 || x > x1 || y < y0 || y > y1) return false;
  const cx = Math.max(x0 + r, Math.min(x, x1 - r));
  const cy = Math.max(y0 + r, Math.min(y, y1 - r));
  return (x - cx) ** 2 + (y - cy) ** 2 <= r * r;
}
function inCircle(x, y, cx, cy, r) { return (x - cx) ** 2 + (y - cy) ** 2 <= r * r; }
function inRect(x, y, x0, y0, x1, y1, r) { return inRoundRect(x, y, x0, y0, x1, y1, r); }

// distance from a point to a cubic bezier curve (sampled as a polyline)
function cubicPoints(ax, ay, bx, by, cx, cy, dx, dy) {
  const pts = [];
  for (let i = 0; i <= 24; i++) {
    const t = i / 24, m = 1 - t;
    pts.push([
      m * m * m * ax + 3 * m * m * t * bx + 3 * m * t * t * cx + t * t * t * dx,
      m * m * m * ay + 3 * m * m * t * by + 3 * m * t * t * cy + t * t * t * dy,
    ]);
  }
  return pts;
}
function distPolyline(px, py, pts) {
  let best = Infinity;
  for (let i = 0; i < pts.length - 1; i++) {
    const [ax, ay] = pts[i], [bx, by] = pts[i + 1];
    const dx = bx - ax, dy = by - ay;
    const len2 = dx * dx + dy * dy;
    const t = len2 ? Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) : 0;
    const d = Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
    if (d < best) best = d;
  }
  return best;
}

// SVG path coordinates are in a 512x512 viewBox: divide by 512.
const ROOTS = [
  { pts: cubicPoints(256 / 512, 320 / 512, 236 / 512, 356 / 512, 200 / 512, 362 / 512, 170 / 512, 386 / 512), half: 11 / 512 },
  { pts: cubicPoints(256 / 512, 320 / 512, 276 / 512, 356 / 512, 312 / 512, 362 / 512, 342 / 512, 386 / 512), half: 11 / 512 },
  { pts: cubicPoints(256 / 512, 320 / 512, 250 / 512, 360 / 512, 244 / 512, 388 / 512, 256 / 512, 414 / 512), half: 10 / 512 },
];

// normalized shape test (u,v in 0..1) -> [r,g,b,a]
// opts: { radius: corner radius (0 = full square), scale: drawing scale around center }
function sample(u, v, opts) {
  const radius = opts.radius;
  if (radius > 0 && !inRoundRect(u, v, 0, 0, 1, 1, radius)) return [0, 0, 0, 0];
  let col = GREEN;

  // scale around center (maskable safe zone)
  const s = opts.scale || 1;
  const x = 0.5 + (u - 0.5) / s, y = 0.5 + (v - 0.5) / s;

  // halo behind the tree
  if (inCircle(x, y, 256 / 512, 196 / 512, 120 / 512)) col = HALO;

  // roots (drawn under trunk)
  for (const root of ROOTS) {
    if (distPolyline(x, y, root.pts) < root.half) col = CREAM;
  }
  // trunk: rect x=240 y=236 w=32 h=96 rx=12
  if (inRect(x, y, 240 / 512, 236 / 512, 272 / 512, 332 / 512, 12 / 512)) col = CREAM;

  // canopy (same order as the SVG)
  if (inCircle(x, y, 256 / 512, 150 / 512, 58 / 512)) col = GOLD;
  if (inCircle(x, y, 196 / 512, 196 / 512, 46 / 512)) col = TERRA;
  if (inCircle(x, y, 316 / 512, 196 / 512, 46 / 512)) col = TERRA;
  if (inCircle(x, y, 256 / 512, 216 / 512, 52 / 512)) col = GOLD;

  return [col[0], col[1], col[2], 255];
}

function render(size, opts) {
  const SS = 4;
  const buf = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
        const u = (x + (sx + 0.5) / SS) / size, v = (y + (sy + 0.5) / SS) / size;
        const c = sample(u, v, opts);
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
const jobs = [
  // rounded icon, transparent corners: "any" icons and favicons
  { file: 'icon-192.png', size: 192, opts: { radius: 112 / 512, scale: 1 } },
  { file: 'icon-512.png', size: 512, opts: { radius: 112 / 512, scale: 1 } },
  // full-bleed square, drawing in the central 80% safe zone: Android maskable
  { file: 'icon-maskable-512.png', size: 512, opts: { radius: 0, scale: 0.8 } },
  // full-bleed square: iOS home screen (iOS rounds the corners itself)
  { file: 'icon-180.png', size: 180, opts: { radius: 0, scale: 1 } },
];
for (const job of jobs) {
  fs.writeFileSync(path.join(dir, job.file), render(job.size, job.opts));
  console.log(`icons/${job.file} written`);
}
