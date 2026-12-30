import { zipSync } from 'fflate';
import { SOURCE_FILES, AUDIO_SUBFOLDERS } from '../data/sources';
import { INCLUDED_IMAGE_ZIP_PATHS } from './art';
import { downloadTextBlob } from './bundles';

export function downloadBlob(filename: string, blob: Blob): void {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 5000);
}

export function downloadSourceFile(zipPath: string, content: string): void {
  const fname = zipPath.split('/').pop() || 'file.txt';
  const mime = fname.endsWith('.json') ? 'application/json' : 'text/plain;charset=utf-8';
  downloadTextBlob(fname, content, mime);
}

export interface ZipResult {
  countText: number;
  countBinary: number;
  sizeKb: number;
  usedBinary: boolean;
}

export async function downloadFullGodotZip(onStatus?: (msg: string) => void): Promise<ZipResult> {
  onStatus?.('Packing GDScript, .tscn, schemas, docs & manifest…');
  const files: Record<string, Uint8Array> = {};
  const enc = new TextEncoder();
  for (const sf of SOURCE_FILES) {
    files[sf.zipPath] = enc.encode(sf.content);
  }
  for (const dir of AUDIO_SUBFOLDERS) {
    files[dir] = new Uint8Array(0);
  }

  const fetchPaths = [
    ...INCLUDED_IMAGE_ZIP_PATHS,
    'assets/fonts/Cinzel.ttf',
    'assets/fonts/EBGaramond.ttf',
    'assets/fonts/EBGaramond-Italic.ttf',
  ];

  let binCount = 0;
  try {
    const results = await Promise.all(
      fetchPaths.map(async (relPath) => {
        const res = await fetch(relPath);
        if (!res.ok) throw new Error(String(res.status));
        const buf = new Uint8Array(await res.arrayBuffer());
        return [relPath, buf] as const;
      }),
    );
    for (const [p, data] of results) {
      files[p] = data;
      binCount++;
    }
  } catch {
    binCount = 0;
  }

  if (binCount === 0) {
    files['ASSETS_IN_ZIP_NOTE.txt'] = enc.encode(
      'This browser session could not fetch binary images/fonts via fetch() (e.g. opened via file://).\n' +
      'Use the prebuilt downloads/tablechronicle-phase1-godot.zip when served from dist/, or copy godot/assets/ from the repository.\n',
    );
  }

  onStatus?.('Compressing zip…');
  const zipped = zipSync(files, { level: 6 });
  const blob = new Blob([zipped as Uint8Array<ArrayBuffer>], { type: 'application/zip' });
  const filename = binCount > 0 ? 'TableChronicle-Phase1-Godot.zip' : 'TableChronicle-Phase1-SourceOnly.zip';
  downloadBlob(filename, blob);
  return {
    countText: SOURCE_FILES.length,
    countBinary: binCount,
    sizeKb: Math.round(blob.size / 1024),
    usedBinary: binCount > 0,
  };
}
