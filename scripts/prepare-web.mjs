import { mkdir, copyFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });
await copyFile(resolve(root, 'wdrvm-cloud.html'), resolve(out, 'index.html'));
console.log('Prepared WDRVM 2027 web assets for the Android application.');
