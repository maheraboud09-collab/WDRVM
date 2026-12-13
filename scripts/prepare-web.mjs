import { mkdir, copyFile, cp } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });

// Package the full industrial dashboard the user approved, not the simplified root page.
await copyFile(resolve(root, 'wdrvm-cloud.html'), resolve(out, 'index.html'));
await copyFile(resolve(root, 'manifest.webmanifest'), resolve(out, 'manifest.webmanifest'));
await copyFile(resolve(root, 'sw.js'), resolve(out, 'sw.js'));
await cp(resolve(root, 'icons'), resolve(out, 'icons'), { recursive: true });

console.log('Prepared the full WDRVM industrial dashboard for the Android application.');
