import { readFile } from 'node:fs/promises';

const html = await readFile('wdrvm-cloud.html', 'utf8');
const scripts = [...html.matchAll(/<script\\b([^>]*)>([\\s\\S]*?)<\\/script\\s*>/gi)];
let checked = 0;
for (const [, attrs, body] of scripts) {
  if (/\\bsrc\\s*=/.test(attrs) || !body.trim()) continue;
  try {
    new Function(body);
    checked++;
  } catch (error) {
    console.error(`Inline script ${checked + 1} failed syntax validation: ${error.message}`);
    process.exitCode = 1;
  }
}
if (checked === 0) {
  console.error('No inline application scripts were found.');
  process.exitCode = 1;
} else if (!process.exitCode) {
  console.log(`Validated ${checked} inline application scripts.`);
}
