import { mkdir, copyFile, cp } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });

// The production PWA is index.html. Do not package the older prototype page.
await copyFile(resolve(root, 'index.html'), resolve(out, 'index.html'));
await copyFile(resolve(root, 'manifest.webmanifest'), resolve(out, 'manifest.webmanifest'));
await copyFile(resolve(root, 'sw.js'), resolve(out, 'sw.js'));
await cp(resolve(root, 'icons'), resolve(out, 'icons'), { recursive: true });

console.log('Prepared the WDRVM production web app, manifest, service worker, and icons for Capacitor.');
