import { mkdir, copyFile, cp } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = process.cwd();
const out = resolve(root, 'www');
await mkdir(out, { recursive: true });

// This is the WDRVM interface the user has been developing and explicitly identified.
await copyFile(resolve(root, 'wdrvm-cloud.html'), resolve(out, 'index.html'));
await copyFile(resolve(root, 'manifest.webmanifest'), resolve(out, 'manifest.webmanifest'));
await copyFile(resolve(root, 'sw.js'), resolve(out, 'sw.js'));
await cp(resolve(root, 'icons'), resolve(out, 'icons'), { recursive: true });
await cp(resolve(root, 'enhancements'), resolve(out, 'enhancements'), { recursive: true });

// Bundle the exact prepared web application into the native Android APK.
const androidAssets = resolve(root, 'android/app/src/main/assets');
await mkdir(androidAssets, { recursive: true });
await cp(out, androidAssets, { recursive: true });

console.log('Prepared the intended WDRVM cloud industrial application for Android.');
