// Exact BigInt port of godot/networking/room_code.gd — same alphabet, layout and CRC-5.

export const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
export const DEFAULT_PORT = 7777;

export function isValidIpv4(ip: string): boolean {
  const parts = ip.trim().split('.');
  if (parts.length !== 4) return false;
  for (const p of parts) {
    if (p.length === 0 || p.length > 3) return false;
    for (let i = 0; i < p.length; i++) {
      const ch = p.charCodeAt(i);
      if (ch < 48 || ch > 57) return false;
    }
    const n = parseInt(p, 10);
    if (n < 0 || n > 255) return false;
  }
  return true;
}

export function normalize(codeText: string): string {
  return codeText
    .toUpperCase()
    .replace(/-/g, '')
    .replace(/ /g, '')
    .replace(/\./g, '')
    .replace(/O/g, '0')
    .replace(/I/g, '1')
    .replace(/L/g, '1');
}

export function formatInput(rawText: string): string {
  let clean = normalize(rawText);
  if (clean.length > 8) clean = clean.slice(0, 8);
  if (clean.length > 4) return clean.slice(0, 4) + '-' + clean.slice(4);
  return clean;
}

function crc5(body: bigint): bigint {
  let rem = BigInt(0x1f);
  for (let bitIndex = 34; bitIndex >= 0; bitIndex--) {
    const bit = (body >> BigInt(bitIndex)) & 1n;
    const top = (rem >> 4n) & 1n;
    rem = ((rem << 1n) & 31n) | bit;
    if (top === 1n) rem ^= 0x15n;
  }
  return rem;
}

export function encode(ip: string, port: number = DEFAULT_PORT): string {
  if (!isValidIpv4(ip)) return '';
  const slot = port - DEFAULT_PORT;
  if (slot < 0 || slot > 7) return '';
  const [a, b, c, d] = ip.trim().split('.').map(Number);
  const ipU32 = (BigInt(a) << 24n) | (BigInt(b) << 16n) | (BigInt(c) << 8n) | BigInt(d);
  const body = (ipU32 << 3n) | BigInt(slot);
  const value = (body << 5n) | crc5(body);
  let out = '';
  for (let shift = 35; shift >= 0; shift -= 5) {
    const idx = Number((value >> BigInt(shift)) & 31n);
    out += ALPHABET.charAt(idx);
  }
  return out.slice(0, 4) + '-' + out.slice(4);
}

export interface DecodeResult {
  ok: boolean;
  ip: string;
  port: number;
  error: string;
}

export function decode(codeText: string): DecodeResult {
  const clean = normalize(codeText);
  if (clean.length !== 8) {
    return { ok: false, ip: '', port: DEFAULT_PORT, error: 'Room code must have 8 characters (XXXX-XXXX).' };
  }
  let value = 0n;
  for (let i = 0; i < clean.length; i++) {
    const idx = ALPHABET.indexOf(clean.charAt(i));
    if (idx < 0) {
      return { ok: false, ip: '', port: DEFAULT_PORT, error: 'Room code contains an invalid character.' };
    }
    value = (value << 5n) | BigInt(idx);
  }
  const body = value >> 5n;
  if ((value & 31n) !== crc5(body)) {
    return { ok: false, ip: '', port: DEFAULT_PORT, error: "Code check failed — re-read the GM's code (CRC mismatch)." };
  }
  const ipU32 = (body >> 3n) & 0xffffffffn;
  const oa = Number((ipU32 >> 24n) & 255n);
  const ob = Number((ipU32 >> 16n) & 255n);
  const oc = Number((ipU32 >> 8n) & 255n);
  const od = Number(ipU32 & 255n);
  if (oa === 0 || oa >= 224) {
    return { ok: false, ip: '', port: DEFAULT_PORT, error: 'Code does not contain a usable LAN IPv4 address.' };
  }
  return { ok: true, ip: `${oa}.${ob}.${oc}.${od}`, port: DEFAULT_PORT + Number(body & 7n), error: '' };
}

export function parseManualAddress(text: string): DecodeResult {
  let s = text.trim();
  if (s.startsWith('ws://')) s = s.slice(5);
  else if (s.startsWith('wss://')) s = s.slice(6);
  if (s.endsWith('/')) s = s.slice(0, -1);
  let port = DEFAULT_PORT;
  let host = s;
  const colon = s.indexOf(':');
  if (colon >= 0) {
    host = s.slice(0, colon);
    const pStr = s.slice(colon + 1);
    if (!pStr) return { ok: false, ip: '', port, error: "Missing port after ':'." };
    if (!/^[0-9]+$/.test(pStr)) return { ok: false, ip: '', port, error: 'Port must be numeric (1-65535).' };
    port = parseInt(pStr, 10);
  }
  if (!isValidIpv4(host)) {
    return { ok: false, ip: '', port, error: 'Manual address needs a valid IPv4 (e.g. 192.168.1.50:7777).' };
  }
  if (port < 1 || port > 65535) return { ok: false, ip: '', port, error: 'Port out of range (1-65535).' };
  return { ok: true, ip: host, port, error: '' };
}
