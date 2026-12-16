import { mkdir, copyFile, cp } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });

// Package the same production entry point served on GitHub Pages.
const files = [
  'index.html',
  'records-legacy.html',
  'manifest.webmanifest',
  'sw.js',
  'wdrvm-2027-enterprise.js',
  'wdrvm-2027-ai-client.js',
  'wdrvm-internal-industrial-engine.js'
];

for (const file of files) {
  await copyFile(resolve(root, file), resolve(out, file));
}
await cp(resolve(root, 'icons'), resolve(out, 'icons'), { recursive: true });

console.log('Prepared WDRVM 2027 production web app for Capacitor Android.');
