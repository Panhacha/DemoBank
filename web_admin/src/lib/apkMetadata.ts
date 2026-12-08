export interface ApkMetadata {
  versionName: string | null;
  versionCode: number | null;
}

/**
 * Extracts `versionCode` and `versionName` directly from an Android `.apk`
 * archive's binary `AndroidManifest.xml` in the browser (no external packages).
 */
export async function readApkMetadata(file: File): Promise<ApkMetadata> {
  try {
    // Read ZIP End of Central Directory near the end of the file.
    const tailSize = Math.min(file.size, 65536);
    const tailBuf = new Uint8Array(await file.slice(file.size - tailSize).arrayBuffer());
    let eocdOffset = -1;
    for (let i = tailBuf.length - 22; i >= 0; i--) {
      if (
        tailBuf[i] === 0x50 &&
        tailBuf[i + 1] === 0x4b &&
        tailBuf[i + 2] === 0x05 &&
        tailBuf[i + 3] === 0x06
      ) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset < 0) return { versionName: null, versionCode: null };

    const tailView = new DataView(tailBuf.buffer);
    const cdSize = tailView.getUint32(eocdOffset + 12, true);
    const cdOffset = tailView.getUint32(eocdOffset + 16, true);
    const cdBuf = new Uint8Array(
      await file.slice(cdOffset, cdOffset + cdSize).arrayBuffer()
    );
    const cdView = new DataView(cdBuf.buffer);

    let ptr = 0;
    let manifestCompMethod = -1;
    let manifestCompSize = 0;
    let manifestLocalOffset = -1;

    while (ptr + 46 <= cdBuf.length) {
      if (cdView.getUint32(ptr, true) !== 0x02014b50) break;
      const method = cdView.getUint16(ptr + 10, true);
      const compSize = cdView.getUint32(ptr + 20, true);
      const nameLen = cdView.getUint16(ptr + 28, true);
      const extraLen = cdView.getUint16(ptr + 30, true);
      const commentLen = cdView.getUint16(ptr + 32, true);
      const localOff = cdView.getUint32(ptr + 42, true);
      const name = new TextDecoder().decode(
        cdBuf.subarray(ptr + 46, ptr + 46 + nameLen)
      );
      if (name === 'AndroidManifest.xml') {
        manifestCompMethod = method;
        manifestCompSize = compSize;
        manifestLocalOffset = localOff;
        break;
      }
      ptr += 46 + nameLen + extraLen + commentLen;
    }

    if (manifestLocalOffset < 0) return { versionName: null, versionCode: null };

    const lfhBuf = new Uint8Array(
      await file.slice(manifestLocalOffset, manifestLocalOffset + 30).arrayBuffer()
    );
    const lfhView = new DataView(lfhBuf.buffer);
    const lfhNameLen = lfhView.getUint16(26, true);
    const lfhExtraLen = lfhView.getUint16(28, true);
    const dataStart = manifestLocalOffset + 30 + lfhNameLen + lfhExtraLen;
    const rawData = new Uint8Array(
      await file.slice(dataStart, dataStart + manifestCompSize).arrayBuffer()
    );

    let xmlBytes: Uint8Array;
    if (manifestCompMethod === 0) {
      xmlBytes = rawData;
    } else if (manifestCompMethod === 8 && typeof DecompressionStream !== 'undefined') {
      const ds = new DecompressionStream('deflate-raw');
      const writer = ds.writable.getWriter();
      const writePromise = writer.write(rawData).then(() => writer.close());
      const outBuf = await new Response(ds.readable).arrayBuffer();
      await writePromise;
      xmlBytes = new Uint8Array(outBuf);
    } else {
      return { versionName: null, versionCode: null };
    }

    return parseBinaryAxmlVersion(xmlBytes);
  } catch {
    return { versionName: null, versionCode: null };
  }
}

function parseBinaryAxmlVersion(buf: Uint8Array): ApkMetadata {
  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  if (buf.length < 16 || view.getUint16(0, true) !== 0x0003) {
    return { versionName: null, versionCode: null };
  }

  let strings: string[] = [];
  let offset = 8;

  while (offset + 8 <= buf.length) {
    const chunkType = view.getUint16(offset, true);
    const headerSize = view.getUint16(offset + 2, true);
    const chunkSize = view.getUint32(offset + 4, true);
    if (chunkSize < 8 || offset + chunkSize > buf.length) break;

    if (chunkType === 0x0001 && offset + 28 <= buf.length) {
      // RES_STRING_POOL_TYPE
      const stringCount = view.getUint32(offset + 8, true);
      const flags = view.getUint32(offset + 16, true);
      const stringsStart = offset + view.getUint32(offset + 20, true);
      const isUtf8 = (flags & (1 << 8)) !== 0;

      strings = [];
      for (let i = 0; i < stringCount; i++) {
        const strOff = stringsStart + view.getUint32(offset + headerSize + i * 4, true);
        if (strOff >= buf.length) {
          strings.push('');
          continue;
        }
        if (isUtf8) {
          let p = strOff;
          const u16Len = buf[p] & 0x80 ? (((buf[p] & 0x7f) << 8) | buf[p + 1]) : buf[p];
          p += buf[p] & 0x80 ? 2 : 1;
          void u16Len;
          const byteLen = buf[p] & 0x80 ? (((buf[p] & 0x7f) << 8) | buf[p + 1]) : buf[p];
          p += buf[p] & 0x80 ? 2 : 1;
          strings.push(new TextDecoder('utf-8').decode(buf.subarray(p, p + byteLen)));
        } else {
          let p = strOff;
          const len = view.getUint16(p, true);
          p += 2;
          strings.push(new TextDecoder('utf-16le').decode(buf.subarray(p, p + len * 2)));
        }
      }
    } else if (chunkType === 0x0102 && offset + 36 <= buf.length) {
      // RES_XML_START_ELEMENT_TYPE
      const elemNameIdx = view.getInt32(offset + 20, true);
      const elemName = strings[elemNameIdx] ?? '';
      if (elemName === 'manifest') {
        const attrStart = offset + 16 + view.getUint16(offset + 24, true);
        const attrSize = view.getUint16(offset + 26, true);
        const attrCount = view.getUint16(offset + 28, true);
        let versionCode: number | null = null;
        let versionName: string | null = null;

        for (let a = 0; a < attrCount; a++) {
          const ap = attrStart + a * attrSize;
          if (ap + 20 > offset + chunkSize) break;
          const attrNameIdx = view.getInt32(ap + 4, true);
          const attrName = strings[attrNameIdx] ?? '';
          const rawValIdx = view.getInt32(ap + 8, true);
          const dataType = buf[ap + 15];
          const data = view.getUint32(ap + 16, true);

          if (attrName === 'versionCode' && (dataType === 0x10 || dataType === 0x11)) {
            versionCode = data;
          } else if (attrName === 'versionName') {
            if (dataType === 0x03 && rawValIdx >= 0 && rawValIdx < strings.length) {
              versionName = strings[rawValIdx];
            } else if (dataType === 0x03 && data < strings.length) {
              versionName = strings[data];
            }
          }
        }
        return { versionName, versionCode };
      }
    }

    offset += chunkSize;
  }

  return { versionName: null, versionCode: null };
}

