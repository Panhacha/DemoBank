import { supabaseAnonKey, supabaseUrl } from './supabase';

const TUS_CHUNK_SIZE = 6 * 1024 * 1024; // 6 MB recommended by Supabase Storage
const MAX_CHUNK_RETRIES = 4;

function encodeBase64Utf8(value: string): string {
  const bytes = new TextEncoder().encode(value);
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

function buildUploadMetadata(entries: Record<string, string>): string {
  return Object.entries(entries)
    .map(([k, v]) => `${k} ${encodeBase64Utf8(v)}`)
    .join(',');
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export interface TusUploadOptions {
  bucketName: string;
  objectPath: string;
  file: File;
  accessToken: string;
  contentType?: string;
  cacheControl?: string;
  onProgress?: (percent: number) => void;
}

/**
 * Uploads large binaries (such as ~42 MB Android APKs) in 6 MB TUS chunks with
 * automatic per-chunk retry & HEAD offset recovery so transient HTTP/2 resets
 * (`ERR_HTTP2_PROTOCOL_ERROR`) do not fail the entire upload.
 */
export async function uploadFileResumable({
  bucketName,
  objectPath,
  file,
  accessToken,
  contentType = 'application/vnd.android.package-archive',
  cacheControl = '3600',
  onProgress,
}: TusUploadOptions): Promise<void> {
  const endpoint = `${supabaseUrl.replace(/\/+$/, '')}/storage/v1/upload/resumable`;

  const metadata = buildUploadMetadata({
    bucketName,
    objectName: objectPath,
    contentType,
    cacheControl,
  });

  const authHeaders: Record<string, string> = {
    Authorization: `Bearer ${accessToken}`,
    apikey: supabaseAnonKey,
    'Tus-Resumable': '1.0.0',
  };

  let createRes: Response | null = null;
  let lastCreateErr: unknown;
  for (let attempt = 1; attempt <= 3; attempt += 1) {
    try {
      createRes = await fetch(endpoint, {
        method: 'POST',
        headers: {
          ...authHeaders,
          'Upload-Length': String(file.size),
          'Upload-Metadata': metadata,
          'x-upsert': 'true',
        },
      });
      if (createRes.ok || createRes.status === 201) break;
      const body = await createRes.text().catch(() => '');
      throw new Error(`TUS create failed (${createRes.status}): ${body || createRes.statusText}`);
    } catch (err) {
      lastCreateErr = err;
      if (attempt < 3) await delay(500 * attempt);
    }
  }

  if (!createRes || (!createRes.ok && createRes.status !== 201)) {
    throw lastCreateErr instanceof Error
      ? lastCreateErr
      : new Error('Failed to initialize resumable upload');
  }

  const locationHeader = createRes.headers.get('Location') ?? createRes.headers.get('location');
  if (!locationHeader) {
    throw new Error('Missing TUS upload Location header');
  }

  const uploadUrl = new URL(locationHeader, endpoint).toString();
  let offset = 0;
  onProgress?.(0);

  while (offset < file.size) {
    const end = Math.min(offset + TUS_CHUNK_SIZE, file.size);
    const chunk = file.slice(offset, end);

    let chunkUploaded = false;
    let lastChunkErr: unknown;

    for (let attempt = 1; attempt <= MAX_CHUNK_RETRIES; attempt += 1) {
      try {
        const patchRes = await fetch(uploadUrl, {
          method: 'PATCH',
          headers: {
            ...authHeaders,
            'Upload-Offset': String(offset),
            'Content-Type': 'application/offset+octet-stream',
          },
          body: chunk,
        });

        if (patchRes.ok) {
          const nextHeader =
            patchRes.headers.get('Upload-Offset') ?? patchRes.headers.get('upload-offset');
          const parsedNext = nextHeader ? Number(nextHeader) : end;
          offset = Number.isFinite(parsedNext) && parsedNext >= end ? parsedNext : end;
          chunkUploaded = true;
          break;
        }

        const errText = await patchRes.text().catch(() => '');
        // 409 Conflict means server already holds a different offset; query HEAD to resync
        if (patchRes.status === 409 || patchRes.status >= 500) {
          const headRes = await fetch(uploadUrl, {
            method: 'HEAD',
            headers: authHeaders,
          }).catch(() => null);
          const serverOffsetHeader =
            headRes?.headers.get('Upload-Offset') ?? headRes?.headers.get('upload-offset');
          if (serverOffsetHeader) {
            const serverOffset = Number(serverOffsetHeader);
            if (Number.isFinite(serverOffset) && serverOffset >= offset) {
              offset = serverOffset;
              if (offset >= end) {
                chunkUploaded = true;
                break;
              }
            }
          }
        }
        throw new Error(`Chunk upload HTTP ${patchRes.status}: ${errText || patchRes.statusText}`);
      } catch (err) {
        lastChunkErr = err;
        if (attempt < MAX_CHUNK_RETRIES) {
          // Resync offset with server before retrying in case the chunk landed before TCP drop
          const headRes = await fetch(uploadUrl, {
            method: 'HEAD',
            headers: authHeaders,
          }).catch(() => null);
          const serverOffsetHeader =
            headRes?.headers.get('Upload-Offset') ?? headRes?.headers.get('upload-offset');
          if (serverOffsetHeader) {
            const serverOffset = Number(serverOffsetHeader);
            if (Number.isFinite(serverOffset) && serverOffset > offset) {
              offset = serverOffset;
              if (offset >= end) {
                chunkUploaded = true;
                break;
              }
            }
          }
          await delay(700 * attempt);
        }
      }
    }

    if (!chunkUploaded) {
      throw lastChunkErr instanceof Error
        ? lastChunkErr
        : new Error('Chunked APK upload failed');
    }

    const pct = Math.min(100, Math.round((offset / file.size) * 100));
    onProgress?.(pct);
  }
}

