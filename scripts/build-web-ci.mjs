import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { inflateRawSync } from 'node:zlib';

const version = '4.7.2-stable';
const base = `https://github.com/godotengine/godot-builds/releases/download/${version}/Godot_v${version}`;
const scratch = mkdtempSync(join(tmpdir(), 'grau-godot-'));

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { stdio: 'inherit', ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`${command} exited with ${result.status}`);
  return result.stdout;
}

function download(url, file, extra = []) {
  run('curl', ['--fail', '--location', '--silent', '--show-error', '--retry', '2',
    '--max-time', '110', '--max-filesize', '200000000', ...extra, '--output', file, url]);
}

function verify(bytes, expected) {
  if (createHash('sha256').update(bytes).digest('hex') !== expected) {
    throw new Error('Godot download checksum mismatch');
  }
}

try {
  const engineZip = join(scratch, 'engine.zip');
  const engineName = `Godot_v${version}_linux.x86_64`;
  download(`${base}_linux.x86_64.zip`, engineZip);
  verify(readFileSync(engineZip), 'cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4');
  const engine = join(scratch, engineName);
  writeFileSync(engine, run('unzip', ['-p', engineZip, engineName], {
    stdio: ['ignore', 'pipe', 'inherit'], maxBuffer: 180 * 1024 * 1024,
  }));
  chmodSync(engine, 0o755);

  // Fetch just the single-threaded Web template from the pinned Godot archive.
  const rangeFile = join(scratch, 'web-range');
  download(`${base}_export_templates.tpz?mina-web-template=4.7.2`, rangeFile,
    ['--range', '1053533745-1063755633', '--max-filesize', '11000000']);
  const record = readFileSync(rangeFile);
  if (record.length !== 10221889 || record.readUInt32LE(0) !== 0x04034b50 || record.readUInt16LE(8) !== 8) {
    throw new Error('Unexpected Web template ZIP record');
  }
  const nameLength = record.readUInt16LE(26);
  if (record.toString('utf8', 30, 30 + nameLength) !== 'templates/web_nothreads_release.zip') {
    throw new Error('Unexpected Web template archive entry');
  }
  const start = 30 + nameLength + record.readUInt16LE(28);
  const template = inflateRawSync(record.subarray(start, start + 10221796));
  verify(template, 'd3ee2f08cef0cf3cf6678a6355a92a8db48ccdd35cbd2e8bfd5f0e8a0b4032a0');

  const templates = join(homedir(), '.local', 'share', 'godot', 'export_templates', '4.7.2.stable');
  mkdirSync(templates, { recursive: true });
  writeFileSync(join(templates, 'web_nothreads_release.zip'), template);
  const output = join(process.cwd(), 'public');
  mkdirSync(output, { recursive: true });
  run(engine, ['--headless', '--editor', '--import']);
  run(engine, ['--headless', '--export-release', 'Web', join(output, 'index.html')]);
  const repo = 'hookedonskooma-arch/kenjis-super-awesome-spectacular-soccer-adventure-with-his-big-brothers-help';
  download(`https://github.com/${repo}/releases/download/v0.1.0/Grau-Academy-Licenses.txt`, join(output, 'Grau-Academy-Licenses.txt'));
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
