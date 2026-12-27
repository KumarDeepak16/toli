// node tool/render/render.mjs <out dir> [size] [samples] [names...]
// Renders the cast and game objects on the local GPU through Chrome. Needs puppeteer-core.
import { createRequire } from 'node:module';
import { execSync } from 'node:child_process';
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(join(execSync('npm root -g').toString().trim(), 'x.js'));
const puppeteer = require('puppeteer-core');
const [out, size = '768', spp = '160', ...only] = process.argv.slice(2);
const items = JSON.parse(readFileSync(join(here, 'cast.json'), 'utf8'));
const scene = readFileSync(join(here, 'scene.glsl'), 'utf8');
mkdirSync(out, { recursive: true });
const browser = await puppeteer.launch({ executablePath: process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true, args: ['--use-angle=vulkan', '--enable-gpu', '--ignore-gpu-blocklist', '--force_high_performance_gpu'], protocolTimeout: 180000 });
const page = await browser.newPage();
await page.goto(pathToFileURL(join(here, 'page.html')).href);
console.log(await page.evaluate(() => { const g = document.createElement('canvas').getContext('webgl2'); const e = g.getExtension('WEBGL_debug_renderer_info'); return g.getParameter(e.UNMASKED_RENDERER_WEBGL); }));
for (const [name, j] of Object.entries(items)) {
  if (only.length && !only.includes(name)) continue;
  const t = Date.now();
  try {
    const url = await page.evaluate((s, j, a, b) => render(s, j, a, b), scene, j, +size, +spp);
    writeFileSync(join(out, name + '.png'), Buffer.from(url.split(',')[1], 'base64'));
    console.log(name, Date.now() - t, 'ms');
  } catch (e) { console.log(name, 'FAILED', String(e).slice(0, 600)); }
}
await browser.close();
