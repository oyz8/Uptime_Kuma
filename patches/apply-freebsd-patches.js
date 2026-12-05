#!/usr/bin/env node
// Apply FreeBSD compatibility patches to an Uptime Kuma source tree.
// Pattern-based (no fixed line numbers). Fails loudly when a pattern is
// not found, so an upstream change breaks the build instead of silently
// publishing an unpatched package.
const fs = require('fs');
const path = require('path');

function replaceOnce(relPath, label, search, replacement) {
  const file = path.join(process.cwd(), relPath);
  const content = fs.readFileSync(file, 'utf8');
  if (!content.includes(search)) {
    console.error(`PATCH FAILED [${label}]: pattern not found in ${relPath}`);
    process.exit(1);
  }
  fs.writeFileSync(file, content.replace(search, replacement));
  console.log(`patched [${label}] in ${relPath}`);
}

function commentOutLines(relPath, label, needle) {
  const file = path.join(process.cwd(), relPath);
  const lines = fs.readFileSync(file, 'utf8').split('\n');
  let count = 0;
  const out = lines.map((line) => {
    if (line.includes(needle) && !line.trimStart().startsWith('//')) {
      count += 1;
      return `// ${line}`;
    }
    return line;
  });
  if (count === 0) {
    console.error(`PATCH FAILED [${label}]: no line containing "${needle}" in ${relPath}`);
    process.exit(1);
  }
  fs.writeFileSync(file, out.join('\n'));
  console.log(`commented ${count} line(s) [${label}] in ${relPath}`);
}

// 1) playwright-core: on unsupported platforms, fall back to ~/.cache
//    instead of throwing (FreeBSD has no official Playwright build).
replaceOnce(
  'node_modules/playwright-core/lib/server/registry/index.js',
  'playwright-freebsd-cache-dir',
  "else throw new Error('Unsupported platform: ' + process.platform);",
  'else { cacheDirectory = _path.default.join(os.homedir(), ".cache"); }'
);

// 2) Disable the real-browser monitor type (needs a real browser binary,
//    unavailable on Serv00/CT8).
commentOutLines(
  'server/uptime-kuma-server.js',
  'disable-real-browser-monitor',
  'RealBrowserMonitorType'
);

console.log('All FreeBSD patches applied.');
