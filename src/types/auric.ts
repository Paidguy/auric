export type ThemeMode = 'appleDark' | 'appleLight';

export type AudioQualityTier = 'highEfficiency' | 'lossless' | 'hiResLossless';

export type EqPresetId =
  | 'flat'
  | 'balanced'
  | 'bassBoost'
  | 'vocal'
  | 'acoustic'
  | 'lateNight'
  | 'custom';

export type MainNavTabId = 'home' | 'library' | 'search' | 'settings';

export type RepeatMode = 'off' | 'all' | 'one';

export interface LyricLine {
  timeSec: number;
  text: string;
  translatedText?: string;
  romanizedText?: string;
}

export interface AuricTrack {
  id: string;
  title: string;
  artist: string;
  album: string;
  albumArtist?: string;
  year: number;
  genre: string;
  trackNumber: number;
  durationSec: number;
  format: 'FLAC' | 'ALAC' | 'WAV' | 'DSD64' | 'MP3' | 'AAC' | 'OGG';
  sampleRateHz: number;
  bitDepth: number;
  bitrateKbps: number;
  fileSizeMb: number;
  replayGainDb: number;
  coverUrl: string;
  dominantColor: string;
  secondaryColor?: string;
  favorite: boolean;
  playCount: number;
  dateAddedIso: string;
  lastPlayedIso?: string;
  audioUrl?: string;
  rootFreqHz?: number;
  lyrics: LyricLine[];
}

export interface SmartPlaylistRule {
  field: 'favorite' | 'genre' | 'year' | 'playCount' | 'sampleRateHz';
  operator: 'gte' | 'eq' | 'contains';
  value: number | string | boolean;
}

export interface AuricPlaylist {
  id: string;
  name: string;
  description: string;
  coverColors: [string, string];
  trackIds: string[];
  isSmart?: boolean;
  smartRules?: SmartPlaylistRule[];
}

export interface AuricSettings {
  // Appearance
  themeMode: ThemeMode;
  dynamicArtworkTint: boolean;

  // Audio Quality & Playback
  audioQuality: AudioQualityTier;
  soundCheck: boolean;
  gaplessPlayback: boolean;
  crossfadeSeconds: number;
  autoPlay: boolean;

  // Equalizer
  eqEnabled: boolean;
  eqPreset: EqPresetId;
  eqBands: number[];

  // Lyrics & Timer
  showLyricsTranslation: boolean;
  sleepTimerMinutes: number | null;
}
