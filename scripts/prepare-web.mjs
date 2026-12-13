import { mkdir, copyFile, cp } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });

// The approved, actively developed WDRVM application is the repository root index.html.
// wdrvm-cloud.html is an older prototype and must never be packaged as the app.
await copyFile(resolve(root, 'index.html'), resolve(out, 'index.html'));
await copyFile(resolve(root, 'manifest.webmanifest'), resolve(out, 'manifest.webmanifest'));
await copyFile(resolve(root, 'sw.js'), resolve(out, 'sw.js'));
await cp(resolve(root, 'icons'), resolve(out, 'icons'), { recursive: true });

console.log('Prepared the approved WDRVM production application from index.html.');
