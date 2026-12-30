// Mirrors SaveStore.make_bundle / canonical_json / parse_bundle_text in GDScript (using our pure-TS sha256Hex).

import { sha256Hex } from './sha256';
import type { Dict } from './policy';

export const BUNDLE_FORMAT = 'tablechronicle.export';
export const SCHEMA_VERSION = 1;

export function canonicalJson(value: unknown): string {
  if (Array.isArray(value)) {
    return '[' + value.map((v) => canonicalJson(v)).join(',') + ']';
  }
  if (value !== null && typeof value === 'object') {
    const d = value as Dict;
    const keys = Object.keys(d).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
    return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonicalJson(d[k])).join(',') + '}';
  }
  return JSON.stringify(value);
}

export function makeBundle(kind: string, payload: Dict): Dict {
  return {
    format: BUNDLE_FORMAT,
    schema_version: SCHEMA_VERSION,
    kind,
    exported_at: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
    app_version: '0.1.0-phase1',
    payload: JSON.parse(JSON.stringify(payload)),
    sha256: sha256Hex(canonicalJson(payload)),
  };
}

export function parseBundle(text: string): { ok: boolean; error: string; bundle: Dict | null } {
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    return { ok: false, error: 'Not valid JSON (or malformed characters).', bundle: null };
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return { ok: false, error: 'Not valid JSON (root must be an object).', bundle: null };
  }
  const b = parsed as Dict;
  if (b.format !== BUNDLE_FORMAT) return { ok: false, error: 'Not a TableChronicle export file.', bundle: null };
  if (b.kind !== 'local_profile') return { ok: false, error: `This preview imports local_profile bundles (got "${String(b.kind)}").`, bundle: null };
  const ver = Number(b.schema_version);
  if (!(ver >= 1 && ver <= SCHEMA_VERSION)) return { ok: false, error: `Unsupported schema_version ${ver}.`, bundle: null };
  if (!b.payload || typeof b.payload !== 'object' || Array.isArray(b.payload)) {
    return { ok: false, error: 'Bundle payload must be a JSON object.', bundle: null };
  }
  const expected = sha256Hex(canonicalJson(b.payload));
  if (String(b.sha256 ?? '').toLowerCase() !== expected) {
    return { ok: false, error: 'Integrity check failed: checksum does not match contents.', bundle: null };
  }
  return { ok: true, error: '', bundle: b };
}

export function downloadTextBlob(filename: string, text: string, mime = 'application/json'): void {
  const blob = new Blob([text], { type: mime });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}
