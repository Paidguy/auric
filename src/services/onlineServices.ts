import { LyricLine } from '../types/auric';

const automaticLyricsCache = new Map<string, LyricLine[] | null>();

export function clearLyricsCache(): void {
  automaticLyricsCache.clear();
}

export function getLyricsCacheCount(): number {
  return automaticLyricsCache.size;
}

export function parseLrcString(rawLrc: string): LyricLine[] {
  const lines = rawLrc.split(/\r?\n/);
  const parsed: LyricLine[] = [];
  const timeRegex = /\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]/g;

  for (const raw of lines) {
    const matches = [...raw.matchAll(timeRegex)];
    if (matches.length === 0) continue;
    const text = raw.replace(timeRegex, '').trim();
    if (!text) continue;

    for (const m of matches) {
      const mins = parseInt(m[1], 10);
      const secs = parseInt(m[2], 10);
      const ms = m[3] ? parseInt(m[3].padEnd(3, '0'), 10) : 0;
      const timeSec = Number((mins * 60 + secs + ms / 1000).toFixed(2));
      parsed.push({ timeSec, text });
    }
  }

  return parsed.sort((a, b) => a.timeSec - b.timeSec);
}

/**
 * Generates clean, gallery-grade editorial album artwork without technical metadata overlays.
 */
export function generateAlbumCoverArt(
  title: string,
  artist: string,
  colors: [string, string, string],
  variant: 0 | 1 | 2 | 3 | 4 | 5 = 0
): string {
  const [c1, c2, c3] = colors;
  const safeTitle = title.replace(/&/g, '&amp;').replace(/</g, '&lt;').slice(0, 24);
  const safeArtist = artist.replace(/&/g, '&amp;').replace(/</g, '&lt;').slice(0, 28);

  const motifs: Record<number, string> = {
    0: `
      <circle cx="385" cy="215" r="190" fill="${c3}" fill-opacity="0.34" />
      <circle cx="235" cy="340" r="155" fill="${c2}" fill-opacity="0.45" />
      <circle cx="300" cy="260" r="128" fill="none" stroke="rgba(255,255,255,0.22)" stroke-width="1.2" />
    `,
    1: `
      <rect x="74" y="74" width="452" height="310" rx="28" fill="rgba(255,255,255,0.06)" stroke="rgba(255,255,255,0.16)" stroke-width="1.2" />
      <circle cx="300" cy="228" r="106" fill="${c3}" fill-opacity="0.48" />
      <circle cx="300" cy="228" r="56" fill="${c1}" fill-opacity="0.72" />
    `,
    2: `
      <path d="M0 350 Q180 220 340 295 T600 225 L600 600 L0 600 Z" fill="${c2}" fill-opacity="0.42" />
      <path d="M0 415 Q210 300 410 365 T600 305 L600 600 L0 600 Z" fill="${c1}" fill-opacity="0.65" />
      <circle cx="445" cy="155" r="68" fill="${c3}" fill-opacity="0.58" />
    `,
    3: `
      <ellipse cx="300" cy="245" rx="215" ry="125" transform="rotate(-18 300 245)" fill="${c3}" fill-opacity="0.32" />
      <ellipse cx="300" cy="245" rx="165" ry="92" transform="rotate(14 300 245)" fill="none" stroke="rgba(255,255,255,0.26)" stroke-width="1.5" />
      <circle cx="300" cy="245" r="54" fill="rgba(255,255,255,0.14)" />
    `,
    4: `
      <rect x="115" y="90" width="120" height="300" rx="60" fill="${c3}" fill-opacity="0.30" />
      <rect x="245" y="68" width="120" height="330" rx="60" fill="${c2}" fill-opacity="0.50" />
      <rect x="375" y="112" width="110" height="270" rx="55" fill="${c3}" fill-opacity="0.22" />
    `,
    5: `
      <circle cx="300" cy="240" r="185" fill="none" stroke="${c3}" stroke-opacity="0.24" stroke-width="34" />
      <circle cx="300" cy="240" r="112" fill="${c3}" fill-opacity="0.36" />
      <circle cx="300" cy="240" r="38" fill="#0B0B0D" fill-opacity="0.55" />
    `,
  };

  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="600" height="600">
    <defs>
      <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">
        <stop offset="0%" stop-color="${c1}" />
        <stop offset="56%" stop-color="${c2}" />
        <stop offset="100%" stop-color="#09090B" />
      </linearGradient>
      <radialGradient id="glow" cx="72%" cy="22%" r="64%">
        <stop offset="0%" stop-color="${c3}" stop-opacity="0.58" />
        <stop offset="100%" stop-color="${c1}" stop-opacity="0" />
      </radialGradient>
      <linearGradient id="fade" x1="0%" y1="55%" x2="0%" y2="100%">
        <stop offset="0%" stop-color="#000000" stop-opacity="0" />
        <stop offset="100%" stop-color="#000000" stop-opacity="0.58" />
      </linearGradient>
    </defs>
    <rect width="600" height="600" fill="url(#bg)" />
    <rect width="600" height="600" fill="url(#glow)" />
    ${motifs[variant]}
    <rect width="600" height="600" fill="url(#fade)" />
    <text x="44" y="512" fill="#FFFFFF" font-family="-apple-system, BlinkMacSystemFont, SF Pro Display, Helvetica Neue, sans-serif" font-weight="700" font-size="34" letter-spacing="-0.8">${safeTitle}</text>
    <text x="44" y="548" fill="rgba(255,255,255,0.78)" font-family="-apple-system, BlinkMacSystemFont, SF Pro Text, Helvetica Neue, sans-serif" font-weight="500" font-size="21" letter-spacing="-0.2">${safeArtist}</text>
  </svg>`;

  return `data:image/svg+xml;utf8,${encodeURIComponent(svg)}`;
}

/**
 * Quietly fetches synced lyrics automatically when a local track has none embedded.
 */
export async function fetchAutomaticLyrics(
  title: string,
  artist: string
): Promise<LyricLine[] | null> {
  const cacheKey = `${title.trim().toLowerCase()}::${artist.trim().toLowerCase()}`;
  if (automaticLyricsCache.has(cacheKey)) {
    return automaticLyricsCache.get(cacheKey) ?? null;
  }

  try {
    const params = new URLSearchParams({
      track_name: title.replace(/\(.*?\)/g, '').trim(),
      artist_name: artist.split('&')[0].trim(),
    });
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3200);
    const res = await fetch(`https://lrclib.net/api/search?${params.toString()}`, {
      signal: controller.signal,
    });
    clearTimeout(timer);

    if (res.ok) {
      const data = await res.json();
      if (Array.isArray(data) && data.length > 0) {
        const best = data.find((d) => d.syncedLyrics) || data[0];
        const parsed: LyricLine[] = best.syncedLyrics
          ? parseLrcString(best.syncedLyrics)
          : String(best.plainLyrics || '')
              .split('\n')
              .map((line: string) => line.trim())
              .filter(Boolean)
              .map((text: string, idx: number) => ({ timeSec: idx * 5, text }));

        if (parsed.length > 0) {
          automaticLyricsCache.set(cacheKey, parsed);
          return parsed;
        }
      }
    }
  } catch {
    // Gracefully stay silent when offline or unmatched
  }

  automaticLyricsCache.set(cacheKey, null);
  return null;
}
