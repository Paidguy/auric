import { EQ_FREQUENCIES } from '../data/referenceLibrary';
import { AuricPlaylist, AuricSettings, AuricTrack } from '../types/auric';

const blobUrlCache = new Map<string, string>();
const MAX_CACHE_ENTRIES = 16;

/**
 * Generates a warm, musical 2-channel stereo WAV audio stream for built-in catalog tracks
 * so immediate playback, seeking, EQ adjustments, and Sound Check work out of the box.
 */
export function getOrGenerateMasterAudioUrl(track: AuricTrack): string {
  if (track.audioUrl) return track.audioUrl;

  const existing = blobUrlCache.get(track.id);
  if (existing) return existing;

  if (blobUrlCache.size >= MAX_CACHE_ENTRIES) {
    const oldestKey = blobUrlCache.keys().next().value;
    if (oldestKey) {
      const oldUrl = blobUrlCache.get(oldestKey);
      if (oldUrl) URL.revokeObjectURL(oldUrl);
      blobUrlCache.delete(oldestKey);
    }
  }

  const sampleRate = 24000;
  const durationSeconds = 32;
  const numChannels = 2;
  const numFrames = sampleRate * durationSeconds;
  const bytesPerSample = 2;
  const blockAlign = numChannels * bytesPerSample;
  const dataSize = numFrames * blockAlign;
  const buffer = new ArrayBuffer(44 + dataSize);
  const view = new DataView(buffer);

  const writeStr = (offset: number, str: string) => {
    for (let i = 0; i < str.length; i++) {
      view.setUint8(offset + i, str.charCodeAt(i));
    }
  };

  writeStr(0, 'RIFF');
  view.setUint32(4, 36 + dataSize, true);
  writeStr(8, 'WAVE');
  writeStr(12, 'fmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, numChannels, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * blockAlign, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, 16, true);
  writeStr(36, 'data');
  view.setUint32(40, dataSize, true);

  const baseFreq = track.rootFreqHz || 220;
  const chordProgression = [1.0, 0.8409, 0.7491, 0.8909];

  let offset = 44;
  for (let i = 0; i < numFrames; i++) {
    const t = i / sampleRate;
    const barIdx = Math.floor(t / 4) % chordProgression.length;
    const root = baseFreq * chordProgression[barIdx];
    const third = root * 1.1892;
    const fifth = root * 1.4983;
    const ninth = root * 2.2449;
    const sub = root * 0.5;

    const padEnv = 0.72 + 0.28 * Math.sin(2 * Math.PI * 0.18 * t);
    const beatPhase = (t * 1.8) % 1;
    const kickEnv = Math.exp(-beatPhase * 5.2);
    const arpPhase = (t * 3.6) % 1;
    const pluckEnv = Math.exp(-arpPhase * 6.5);
    const panSwirl = Math.sin(2 * Math.PI * 0.25 * t) * 0.35;

    const coreLeft =
      0.28 * Math.sin(2 * Math.PI * root * t) +
      0.19 * Math.sin(2 * Math.PI * third * t + 0.4) +
      0.16 * Math.sin(2 * Math.PI * (fifth + 0.6) * t) +
      0.12 * pluckEnv * Math.sin(2 * Math.PI * ninth * t) +
      0.25 * kickEnv * Math.sin(2 * Math.PI * sub * t);

    const coreRight =
      0.28 * Math.sin(2 * Math.PI * (root + 0.4) * t) +
      0.19 * Math.sin(2 * Math.PI * third * t - 0.4) +
      0.16 * Math.sin(2 * Math.PI * (fifth - 0.6) * t) +
      0.12 * pluckEnv * Math.sin(2 * Math.PI * (ninth * 1.002) * t + 0.8) +
      0.25 * kickEnv * Math.sin(2 * Math.PI * sub * t);

    const loopFade =
      t < 0.4 ? t / 0.4 : t > durationSeconds - 0.4 ? (durationSeconds - t) / 0.4 : 1.0;

    const leftSample = Math.max(
      -0.96,
      Math.min(0.96, coreLeft * padEnv * (1 - panSwirl * 0.3) * loopFade)
    );
    const rightSample = Math.max(
      -0.96,
      Math.min(0.96, coreRight * padEnv * (1 + panSwirl * 0.3) * loopFade)
    );

    view.setInt16(offset, leftSample * 32767, true);
    view.setInt16(offset + 2, rightSample * 32767, true);
    offset += 4;
  }

  const blob = new Blob([buffer], { type: 'audio/wav' });
  const url = URL.createObjectURL(blob);
  blobUrlCache.set(track.id, url);
  return url;
}

export function revokeAllGeneratedAudioUrls(): void {
  blobUrlCache.forEach((url) => URL.revokeObjectURL(url));
  blobUrlCache.clear();
}

export interface AuricWebAudioNodes {
  ctx: AudioContext;
  preamp: GainNode;
  filters: BiquadFilterNode[];
  limiter: DynamicsCompressorNode;
}

export function createAuricAudioGraph(
  audioEl: HTMLAudioElement
): AuricWebAudioNodes | null {
  try {
    const AudioCtx =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    const ctx = new AudioCtx();
    const source = ctx.createMediaElementSource(audioEl);

    const preamp = ctx.createGain();
    const filters = EQ_FREQUENCIES.map((freq, idx) => {
      const f = ctx.createBiquadFilter();
      f.type =
        idx === 0
          ? 'lowshelf'
          : idx === EQ_FREQUENCIES.length - 1
          ? 'highshelf'
          : 'peaking';
      f.frequency.value = freq.hz;
      f.Q.value = 1.15;
      f.gain.value = 0;
      return f;
    });

    const limiter = ctx.createDynamicsCompressor();
    limiter.threshold.value = -1.2;
    limiter.knee.value = 6;
    limiter.ratio.value = 12;
    limiter.attack.value = 0.003;
    limiter.release.value = 0.15;

    source.connect(preamp);
    let prevNode: AudioNode = preamp;
    filters.forEach((f) => {
      prevNode.connect(f);
      prevNode = f;
    });
    prevNode.connect(limiter);
    limiter.connect(ctx.destination);

    return {
      ctx,
      preamp,
      filters,
      limiter,
    };
  } catch {
    return null;
  }
}

export function syncAudioGraphParameters(
  nodes: AuricWebAudioNodes | null,
  settings: AuricSettings,
  currentTrack: AuricTrack,
  fadeMultiplier = 1.0
): void {
  if (!nodes) return;
  const { ctx, preamp, filters, limiter } = nodes;
  const now = ctx.currentTime;

  filters.forEach((f, idx) => {
    const gain = settings.eqEnabled ? settings.eqBands[idx] || 0 : 0;
    f.gain.setTargetAtTime(Math.max(-12, Math.min(12, gain)), now, 0.015);
  });

  const safeFade = Math.max(0.001, Math.min(1.0, fadeMultiplier));
  const soundCheckDb = settings.soundCheck ? currentTrack.replayGainDb || 0 : 0;
  const maxBoost = settings.eqEnabled ? Math.max(0, ...settings.eqBands) : 0;
  const automaticHeadroomCut = -maxBoost * 0.4;
  const totalDb = soundCheckDb + automaticHeadroomCut;
  const linearGain =
    Math.pow(10, Math.max(-18, Math.min(6, totalDb)) / 20) * safeFade;

  preamp.gain.setTargetAtTime(linearGain, now, 0.025);
  limiter.threshold.setTargetAtTime(-1.2, now, 0.02);
  limiter.ratio.setTargetAtTime(12, now, 0.02);
}

/**
 * Creates a seamless AutoMix / Station queue from a seed song.
 */
export function generateSmartMixTracks(
  seedTrack: AuricTrack,
  allTracks: AuricTrack[],
  limit = 6
): AuricTrack[] {
  const scored = allTracks
    .filter((t) => t.id !== seedTrack.id)
    .map((candidate) => {
      let score = 0;
      if (candidate.genre.toLowerCase() === seedTrack.genre.toLowerCase()) score += 45;
      if (candidate.artist === seedTrack.artist) score += 20;
      if (candidate.favorite) score += 12;
      const freqDiff = Math.abs(
        (candidate.rootFreqHz || 220) - (seedTrack.rootFreqHz || 220)
      );
      score += Math.max(0, 20 - freqDiff * 0.15);
      return { track: candidate, score };
    })
    .sort((a, b) => b.score - a.score);

  return [seedTrack, ...scored.slice(0, Math.max(1, limit - 1)).map((s) => s.track)];
}

export function evaluateSmartPlaylist(
  playlist: AuricPlaylist,
  allTracks: AuricTrack[]
): AuricTrack[] {
  if (!playlist.isSmart || !playlist.smartRules || playlist.smartRules.length === 0) {
    return allTracks.filter((t) => playlist.trackIds.includes(t.id));
  }

  return allTracks.filter((track) =>
    playlist.smartRules!.every((rule) => {
      if (rule.field === 'sampleRateHz') {
        return track.sampleRateHz >= Number(rule.value);
      }
      if (rule.field === 'playCount') {
        return track.playCount >= Number(rule.value);
      }
      if (rule.field === 'year') {
        return rule.operator === 'gte'
          ? track.year >= Number(rule.value)
          : track.year === Number(rule.value);
      }
      if (rule.field === 'genre') {
        return track.genre.toLowerCase().includes(String(rule.value).toLowerCase());
      }
      if (rule.field === 'favorite') {
        return track.favorite === Boolean(rule.value);
      }
      return true;
    })
  );
}

export function syncMediaSession(
  track: AuricTrack,
  isPlaying: boolean,
  currentTimeSec: number,
  handlers: {
    onPlay: () => void;
    onPause: () => void;
    onPrev: () => void;
    onNext: () => void;
    onSeek: (sec: number) => void;
  }
): void {
  if (typeof navigator === 'undefined' || !('mediaSession' in navigator)) return;

  try {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: track.title,
      artist: track.artist,
      album: track.album,
      artwork: [
        {
          src: track.coverUrl,
          sizes: '512x512',
          type: 'image/svg+xml',
        },
      ],
    });

    navigator.mediaSession.playbackState = isPlaying ? 'playing' : 'paused';

    navigator.mediaSession.setActionHandler('play', handlers.onPlay);
    navigator.mediaSession.setActionHandler('pause', handlers.onPause);
    navigator.mediaSession.setActionHandler('previoustrack', handlers.onPrev);
    navigator.mediaSession.setActionHandler('nexttrack', handlers.onNext);
    navigator.mediaSession.setActionHandler('seekto', (details) => {
      if (typeof details.seekTime === 'number') {
        handlers.onSeek(details.seekTime);
      }
    });

    if ('setPositionState' in navigator.mediaSession && track.durationSec > 0) {
      navigator.mediaSession.setPositionState({
        duration: track.durationSec,
        playbackRate: 1.0,
        position: Math.max(0, Math.min(track.durationSec, currentTimeSec)),
      });
    }
  } catch {
    // Ignore unsupported MediaSession actions
  }
}
