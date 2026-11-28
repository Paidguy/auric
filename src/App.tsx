import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ChevronRight,
  Disc,
  FolderPlus,
  Heart,
  Home,
  Library,
  ListMusic,
  ListPlus,
  Moon,
  MoreHorizontal,
  Music,
  Pause,
  Pin,
  Play,
  Plus,
  Radio,
  Search,
  Settings,
  Shuffle,
  SkipForward,
  Sliders,
  Sun,
  User,
  Users,
  X,
} from 'lucide-react';
import {
  AuricPlaylist,
  AuricSettings,
  AuricTrack,
  LyricLine,
  MainNavTabId,
  RepeatMode,
} from './types/auric';
import {
  DEFAULT_SETTINGS,
  INITIAL_PLAYLISTS,
  INITIAL_TRACKS,
} from './data/referenceLibrary';
import {
  AuricWebAudioNodes,
  createAuricAudioGraph,
  evaluateSmartPlaylist,
  generateSmartMixTracks,
  getOrGenerateMasterAudioUrl,
  revokeAllGeneratedAudioUrls,
  syncAudioGraphParameters,
  syncMediaSession,
} from './services/audioEngine';
import {
  clearLyricsCache,
  generateAlbumCoverArt,
} from './services/onlineServices';
import {
  AppleHeaderActionButton,
  getThemeTokens,
  MornyeCardGroup,
  MornyePageHeader,
  MornyePillSelector,
  MornyeRow,
} from './components/MornyeDesignSystem';
import { DualStylePlayerOverlay } from './components/DualStylePlayerOverlay';
import { EqualizerModal } from './components/EqualizerModal';
import { MornyeSettingsViews } from './components/MornyeSettingsViews';
import { formatTime } from './components/InteractiveScrubber';

const SETTINGS_STORAGE_KEY = 'auric_music_settings_v2';
const PINNED_STORAGE_KEY = 'auric_pinned_albums_v2';

type LibraryViewState =
  | { type: 'root' }
  | { type: 'playlists' }
  | { type: 'artists' }
  | { type: 'albums' }
  | { type: 'songs' }
  | { type: 'favorites' }
  | { type: 'albumDetail'; albumName: string }
  | { type: 'artistDetail'; artistName: string }
  | { type: 'playlistDetail'; playlistId: string };

interface AlbumSummary {
  name: string;
  artist: string;
  year: number;
  genre: string;
  coverUrl: string;
  dominantColor: string;
  tracks: AuricTrack[];
  isHiRes: boolean;
}

interface ArtistSummary {
  name: string;
  coverUrl: string;
  dominantColor: string;
  tracks: AuricTrack[];
  albums: AlbumSummary[];
}

const BROWSE_CATEGORIES = [
  { id: 'Classical', label: 'Classical', colors: ['#4A1525', '#FA2D48'] },
  { id: 'Electronic', label: 'Electronic', colors: ['#103552', '#32ADE6'] },
  { id: 'Ambient', label: 'Ambient', colors: ['#4A3510', '#F5C451'] },
  { id: 'Jazz', label: 'Jazz', colors: ['#351754', '#BF5AF2'] },
  { id: 'Favorites', label: 'Favorites', colors: ['#6B142C', '#FF375F'] },
  { id: 'Lossless', label: 'Lossless', colors: ['#0E3B25', '#30D158'] },
] as const;

export function App() {
  // Persisted Settings
  const [settings, setSettings] = useState<AuricSettings>(() => {
    try {
      const saved = localStorage.getItem(SETTINGS_STORAGE_KEY);
      if (saved) {
        return { ...DEFAULT_SETTINGS, ...JSON.parse(saved) };
      }
    } catch {
      // ignore storage errors
    }
    return DEFAULT_SETTINGS;
  });

  useEffect(() => {
    try {
      localStorage.setItem(SETTINGS_STORAGE_KEY, JSON.stringify(settings));
    } catch {
      // ignore storage errors
    }
  }, [settings]);

  // Library State
  const [tracks, setTracks] = useState<AuricTrack[]>(INITIAL_TRACKS);
  const [playlists, setPlaylists] = useState<AuricPlaylist[]>(INITIAL_PLAYLISTS);
  const [pinnedAlbums, setPinnedAlbums] = useState<string[]>(() => {
    try {
      const saved = localStorage.getItem(PINNED_STORAGE_KEY);
      if (saved) return JSON.parse(saved);
    } catch {
      // ignore
    }
    return ['Ghosts in the Glass', 'Chroma 008'];
  });

  useEffect(() => {
    try {
      localStorage.setItem(PINNED_STORAGE_KEY, JSON.stringify(pinnedAlbums));
    } catch {
      // ignore
    }
  }, [pinnedAlbums]);

  // Navigation State
  const [activeTab, setActiveTab] = useState<MainNavTabId>('home');
  const [libraryView, setLibraryView] = useState<LibraryViewState>({ type: 'root' });
  const [searchQuery, setSearchQuery] = useState('');
  const [searchScope, setSearchScope] = useState<'all' | 'songs' | 'albums' | 'lyrics'>('all');

  // Playback & Queue State
  const [queueIds, setQueueIds] = useState<string[]>(() => INITIAL_TRACKS.map((t) => t.id));
  const [currentQueueIndex, setCurrentQueueIndex] = useState(0);
  const [historyIds, setHistoryIds] = useState<string[]>([]);
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentTimeSec, setCurrentTimeSec] = useState(0);
  const [volume, setVolume] = useState(0.84);
  const [isMuted, setIsMuted] = useState(false);
  const [shuffle, setShuffle] = useState(false);
  const [repeatMode, setRepeatMode] = useState<RepeatMode>('off');
  const [sleepRemainingSec, setSleepRemainingSec] = useState<number | null>(null);

  // Overlays & Sheets
  const [isNowPlayingOpen, setIsNowPlayingOpen] = useState(false);
  const [isEqOpen, setIsEqOpen] = useState(false);
  const [isAccountOpen, setIsAccountOpen] = useState(false);
  const [contextTrack, setContextTrack] = useState<AuricTrack | null>(null);
  const [isNewPlaylistOpen, setIsNewPlaylistOpen] = useState(false);
  const [newPlaylistName, setNewPlaylistName] = useState('');
  const [newPlaylistTrackIds, setNewPlaylistTrackIds] = useState<string[]>([]);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  // Scroll-responsive iOS 26 Liquid Glass Tab Bar
  const [isNavMinimized, setIsNavMinimized] = useState(false);
  const lastScrollTopRef = useRef(0);

  // Refs for Web Audio & File Input
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const audioNodesRef = useRef<AuricWebAudioNodes | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const loadedTrackIdRef = useRef<string | null>(null);
  const toastTimerRef = useRef<number | null>(null);

  const showToast = useCallback((msg: string) => {
    setToastMessage(msg);
    if (toastTimerRef.current) window.clearTimeout(toastTimerRef.current);
    toastTimerRef.current = window.setTimeout(() => {
      setToastMessage(null);
    }, 2400);
  }, []);

  const updateSettings = useCallback((patch: Partial<AuricSettings>) => {
    setSettings((prev) => ({ ...prev, ...patch }));
  }, []);

  // Derived Track Lookups
  const trackMap = useMemo(() => {
    const map = new Map<string, AuricTrack>();
    tracks.forEach((t) => map.set(t.id, t));
    return map;
  }, [tracks]);

  const queueTracks = useMemo(
    () =>
      queueIds
        .map((id) => trackMap.get(id))
        .filter((t): t is AuricTrack => Boolean(t)),
    [queueIds, trackMap]
  );

  const currentTrack =
    queueTracks[currentQueueIndex] ?? queueTracks[0] ?? tracks[0];

  const historyTracks = useMemo(
    () =>
      historyIds
        .map((id) => trackMap.get(id))
        .filter((t): t is AuricTrack => Boolean(t)),
    [historyIds, trackMap]
  );

  // Derived Albums & Artists
  const albums = useMemo<AlbumSummary[]>(() => {
    const byAlbum = new Map<string, AuricTrack[]>();
    tracks.forEach((t) => {
      const list = byAlbum.get(t.album) || [];
      list.push(t);
      byAlbum.set(t.album, list);
    });
    return Array.from(byAlbum.entries()).map(([name, albumTracks]) => {
      const sorted = [...albumTracks].sort((a, b) => a.trackNumber - b.trackNumber);
      const first = sorted[0];
      return {
        name,
        artist: first.albumArtist || first.artist,
        year: first.year,
        genre: first.genre,
        coverUrl: first.coverUrl,
        dominantColor: first.dominantColor,
        tracks: sorted,
        isHiRes: sorted.some((t) => t.sampleRateHz >= 88200),
      };
    });
  }, [tracks]);

  const artists = useMemo<ArtistSummary[]>(() => {
    const byArtist = new Map<string, AuricTrack[]>();
    tracks.forEach((t) => {
      const key = t.albumArtist || t.artist.split('&')[0].trim();
      const list = byArtist.get(key) || [];
      list.push(t);
      byArtist.set(key, list);
    });
    return Array.from(byArtist.entries()).map(([name, artistTracks]) => {
      const artistAlbums = albums.filter((a) => a.artist === name);
      return {
        name,
        coverUrl: artistTracks[0].coverUrl,
        dominantColor: artistTracks[0].dominantColor,
        tracks: artistTracks,
        albums: artistAlbums,
      };
    });
  }, [tracks, albums]);

  const favoriteTracks = useMemo(
    () => tracks.filter((t) => t.favorite),
    [tracks]
  );

  const recentlyPlayedTracks = useMemo(() => {
    return [...tracks].sort((a, b) => {
      const da = a.lastPlayedIso ? Date.parse(a.lastPlayedIso) : 0;
      const db = b.lastPlayedIso ? Date.parse(b.lastPlayedIso) : 0;
      return db - da || b.playCount - a.playCount;
    });
  }, [tracks]);

  const libraryStats = useMemo(
    () => ({
      trackCount: tracks.length,
      totalSizeMb: tracks.reduce((sum, t) => sum + t.fileSizeMb, 0),
    }),
    [tracks]
  );

  // Theme Tokens (Pure Apple Music Red #FA2D48)
  const tokens = useMemo(
    () => getThemeTokens(settings.themeMode, '#FA2D48'),
    [settings.themeMode]
  );

  // Sync HTML body background so overscroll always matches
  useEffect(() => {
    document.body.style.backgroundColor = tokens.bgPrimary;
    document.body.style.color = tokens.textPrimary;
  }, [tokens.bgPrimary, tokens.textPrimary]);

  // Cleanup blob URLs on unmount
  useEffect(() => {
    return () => {
      revokeAllGeneratedAudioUrls();
    };
  }, []);

  // Ensure Web Audio Graph is initialized on first play interaction
  const ensureAudioGraph = useCallback(() => {
    if (!audioRef.current) return;
    if (!audioNodesRef.current) {
      audioNodesRef.current = createAuricAudioGraph(audioRef.current);
    }
    if (audioNodesRef.current?.ctx.state === 'suspended') {
      audioNodesRef.current.ctx.resume().catch(() => {});
    }
  }, []);

  // Load Audio Source when currentTrack changes
  useEffect(() => {
    const audioEl = audioRef.current;
    if (!audioEl || !currentTrack) return;

    if (loadedTrackIdRef.current !== currentTrack.id) {
      loadedTrackIdRef.current = currentTrack.id;
      const src = getOrGenerateMasterAudioUrl(currentTrack);
      audioEl.src = src;
      audioEl.currentTime = 0;
      setCurrentTimeSec(0);
    }

    if (isPlaying) {
      ensureAudioGraph();
      audioEl.play().catch(() => {
        setIsPlaying(false);
      });
    } else {
      audioEl.pause();
    }
  }, [currentTrack, isPlaying, ensureAudioGraph]);

  // Sync Volume & Mute
  useEffect(() => {
    if (audioRef.current) {
      audioRef.current.volume = isMuted ? 0 : volume;
    }
  }, [volume, isMuted]);

  // Sync EQ & Sound Check Web Audio Parameters
  useEffect(() => {
    if (!currentTrack) return;
    const sleepFade =
      sleepRemainingSec !== null && sleepRemainingSec <= 15
        ? Math.max(0.05, sleepRemainingSec / 15)
        : 1.0;
    syncAudioGraphParameters(
      audioNodesRef.current,
      settings,
      currentTrack,
      sleepFade
    );
  }, [settings, currentTrack, sleepRemainingSec]);

  // Sleep Timer Countdown
  useEffect(() => {
    if (sleepRemainingSec === null) return;
    if (sleepRemainingSec <= 0) {
      setIsPlaying(false);
      setSleepRemainingSec(null);
      updateSettings({ sleepTimerMinutes: null });
      showToast('Sleep timer paused playback');
      return;
    }
    const timer = window.setInterval(() => {
      setSleepRemainingSec((prev) => (prev !== null ? Math.max(0, prev - 1) : null));
    }, 1000);
    return () => window.clearInterval(timer);
  }, [sleepRemainingSec, updateSettings, showToast]);

  const handleSetSleepTimer = useCallback(
    (minutes: number | null) => {
      updateSettings({ sleepTimerMinutes: minutes });
      setSleepRemainingSec(minutes ? minutes * 60 : null);
      showToast(minutes ? `Sleep timer set for ${minutes} min` : 'Sleep timer off');
    },
    [updateSettings, showToast]
  );

  // Playback Helpers
  const recordTrackPlayed = useCallback((trackId: string) => {
    setTracks((prev) =>
      prev.map((t) =>
        t.id === trackId
          ? {
              ...t,
              playCount: t.playCount + 1,
              lastPlayedIso: new Date().toISOString(),
            }
          : t
      )
    );
  }, []);

  const playQueue = useCallback(
    (trackList: AuricTrack[], startIndex = 0, shouldShuffle = false) => {
      if (trackList.length === 0) return;
      let ordered = [...trackList];
      let targetIdx = startIndex;

      if (shouldShuffle) {
        const picked = ordered[startIndex];
        const rest = ordered.filter((_, i) => i !== startIndex);
        for (let i = rest.length - 1; i > 0; i--) {
          const j = Math.floor(Math.random() * (i + 1));
          [rest[i], rest[j]] = [rest[j], rest[i]];
        }
        ordered = [picked, ...rest];
        targetIdx = 0;
        setShuffle(true);
      }

      if (currentTrack) {
        setHistoryIds((prev) =>
          [currentTrack.id, ...prev.filter((id) => id !== currentTrack.id)].slice(0, 20)
        );
      }

      const nextTrack = ordered[targetIdx];
      setQueueIds(ordered.map((t) => t.id));
      setCurrentQueueIndex(targetIdx);
      setCurrentTimeSec(0);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(nextTrack.id);
    },
    [currentTrack, recordTrackPlayed]
  );

  const handleTogglePlay = useCallback(() => {
    ensureAudioGraph();
    setIsPlaying((prev) => !prev);
  }, [ensureAudioGraph]);

  const handleSeek = useCallback(
    (newTimeSec: number) => {
      const clamped = Math.max(0, Math.min(currentTrack.durationSec, newTimeSec));
      setCurrentTimeSec(clamped);
      if (audioRef.current) {
        const mediaDur = Number.isFinite(audioRef.current.duration)
          ? audioRef.current.duration
          : 32;
        audioRef.current.currentTime =
          mediaDur > 0 ? clamped % Math.max(1, mediaDur) : 0;
      }
    },
    [currentTrack.durationSec]
  );

  const handleNext = useCallback(() => {
    if (queueTracks.length === 0) return;
    if (currentTrack) {
      setHistoryIds((prev) =>
        [currentTrack.id, ...prev.filter((id) => id !== currentTrack.id)].slice(0, 20)
      );
    }

    if (repeatMode === 'one') {
      handleSeek(0);
      setIsPlaying(true);
      return;
    }

    if (shuffle && queueTracks.length > 1) {
      let randIdx = Math.floor(Math.random() * queueTracks.length);
      if (randIdx === currentQueueIndex) {
        randIdx = (currentQueueIndex + 1) % queueTracks.length;
      }
      setCurrentQueueIndex(randIdx);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(queueTracks[randIdx].id);
      return;
    }

    if (currentQueueIndex < queueTracks.length - 1) {
      const nextIdx = currentQueueIndex + 1;
      setCurrentQueueIndex(nextIdx);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(queueTracks[nextIdx].id);
      return;
    }

    if (repeatMode === 'all') {
      setCurrentQueueIndex(0);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(queueTracks[0].id);
      return;
    }

    if (settings.autoPlay && currentTrack) {
      const mix = generateSmartMixTracks(currentTrack, tracks, 5).slice(1);
      if (mix.length > 0) {
        const nextIdx = queueTracks.length;
        setQueueIds((prev) => [...prev, ...mix.map((m) => m.id)]);
        setCurrentQueueIndex(nextIdx);
        loadedTrackIdRef.current = null;
        setIsPlaying(true);
        recordTrackPlayed(mix[0].id);
        return;
      }
    }

    setIsPlaying(false);
  }, [
    queueTracks,
    currentTrack,
    repeatMode,
    shuffle,
    currentQueueIndex,
    settings.autoPlay,
    tracks,
    handleSeek,
    recordTrackPlayed,
  ]);

  const handlePrev = useCallback(() => {
    if (currentTimeSec > 3) {
      handleSeek(0);
      return;
    }
    if (currentQueueIndex > 0) {
      const prevIdx = currentQueueIndex - 1;
      setCurrentQueueIndex(prevIdx);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(queueTracks[prevIdx].id);
    } else if (repeatMode === 'all' && queueTracks.length > 0) {
      const lastIdx = queueTracks.length - 1;
      setCurrentQueueIndex(lastIdx);
      loadedTrackIdRef.current = null;
      setIsPlaying(true);
      recordTrackPlayed(queueTracks[lastIdx].id);
    } else {
      handleSeek(0);
    }
  }, [
    currentTimeSec,
    currentQueueIndex,
    repeatMode,
    queueTracks,
    handleSeek,
    recordTrackPlayed,
  ]);

  // Smooth Playback Clock (advances track duration accurately even when looping generated WAV)
  useEffect(() => {
    if (!isPlaying || !currentTrack) return;
    const interval = window.setInterval(() => {
      setCurrentTimeSec((prev) => {
        const next = prev + 0.25;
        if (next >= currentTrack.durationSec) {
          handleNext();
          return 0;
        }
        return next;
      });
    }, 250);
    return () => window.clearInterval(interval);
  }, [isPlaying, currentTrack, handleNext]);

  // Sync OS MediaSession
  useEffect(() => {
    if (!currentTrack) return;
    syncMediaSession(currentTrack, isPlaying, currentTimeSec, {
      onPlay: () => setIsPlaying(true),
      onPause: () => setIsPlaying(false),
      onPrev: handlePrev,
      onNext: handleNext,
      onSeek: handleSeek,
    });
  }, [currentTrack, isPlaying, currentTimeSec, handlePrev, handleNext, handleSeek]);

  // Queue Manipulation
  const handlePlayNext = useCallback(
    (track: AuricTrack) => {
      setQueueIds((prev) => {
        const copy = [...prev];
        copy.splice(currentQueueIndex + 1, 0, track.id);
        return copy;
      });
      showToast(`Playing “${track.title}” next`);
    },
    [currentQueueIndex, showToast]
  );

  const handleAddToQueue = useCallback(
    (track: AuricTrack) => {
      setQueueIds((prev) => [...prev, track.id]);
      showToast(`Added “${track.title}” to queue`);
    },
    [showToast]
  );

  const handleStartAutoMix = useCallback(
    (seed: AuricTrack) => {
      const mix = generateSmartMixTracks(seed, tracks, 6);
      playQueue(mix, 0, false);
      showToast(`Station started from “${seed.title}”`);
    },
    [tracks, playQueue, showToast]
  );

  const handleMoveQueueItem = useCallback((fromIdx: number, toIdx: number) => {
    setQueueIds((prev) => {
      if (toIdx < 0 || toIdx >= prev.length) return prev;
      const copy = [...prev];
      const [item] = copy.splice(fromIdx, 1);
      copy.splice(toIdx, 0, item);
      return copy;
    });
  }, []);

  const handleRemoveQueueItem = useCallback((idx: number) => {
    setQueueIds((prev) => prev.filter((_, i) => i !== idx));
  }, []);

  const handleClearUpNext = useCallback(() => {
    setQueueIds((prev) => prev.slice(0, currentQueueIndex + 1));
    showToast('Cleared Playing Next');
  }, [currentQueueIndex, showToast]);

  // Library Mutations
  const handleToggleFavorite = useCallback((trackId: string) => {
    setTracks((prev) =>
      prev.map((t) => (t.id === trackId ? { ...t, favorite: !t.favorite } : t))
    );
  }, []);

  const handleTogglePinAlbum = useCallback(
    (albumName: string) => {
      setPinnedAlbums((prev) => {
        const exists = prev.includes(albumName);
        showToast(exists ? `Unpinned ${albumName}` : `Pinned ${albumName}`);
        return exists
          ? prev.filter((name) => name !== albumName)
          : [albumName, ...prev].slice(0, 6);
      });
    },
    [showToast]
  );

  const handleAttachAutomaticLyrics = useCallback(
    (trackId: string, lines: LyricLine[]) => {
      setTracks((prev) =>
        prev.map((t) => (t.id === trackId ? { ...t, lyrics: lines } : t))
      );
    },
    []
  );

  // Import Local Audio Files
  const handleImportFiles = useCallback(
    (files: FileList | null) => {
      if (!files || files.length === 0) return;
      const imported: AuricTrack[] = [];
      const palettes: [string, string, string][] = [
        ['#26101B', '#6A1D3B', '#FA2D48'],
        ['#0D2235', '#1B557E', '#64D2FF'],
        ['#1E1533', '#492D7A', '#BF5AF2'],
        ['#0E281B', '#215E40', '#30D158'],
      ];

      Array.from(files).forEach((file, idx) => {
        const cleanName = file.name.replace(/\.[^/.]+$/, '');
        const parts = cleanName.split(' - ');
        const artist = parts.length > 1 ? parts[0].trim() : 'Local Library';
        const title = parts.length > 1 ? parts.slice(1).join(' - ').trim() : cleanName;
        const ext = (file.name.split('.').pop() || 'FLAC').toUpperCase();
        const format: AuricTrack['format'] =
          ext === 'WAV' || ext === 'ALAC' || ext === 'MP3' || ext === 'AAC' || ext === 'OGG'
            ? ext
            : 'FLAC';
        const palette = palettes[idx % palettes.length];
        const objectUrl = URL.createObjectURL(file);

        imported.push({
          id: `local-${Date.now()}-${idx}`,
          title,
          artist,
          album: 'Local Imports',
          albumArtist: artist,
          year: new Date().getFullYear(),
          genre: 'Library',
          trackNumber: idx + 1,
          durationSec: 210,
          format,
          sampleRateHz: format === 'MP3' || format === 'AAC' ? 44100 : 96000,
          bitDepth: format === 'MP3' || format === 'AAC' ? 16 : 24,
          bitrateKbps: format === 'MP3' ? 320 : 2400,
          fileSizeMb: Math.max(1, Number((file.size / (1024 * 1024)).toFixed(1))),
          replayGainDb: -1.5,
          coverUrl: generateAlbumCoverArt(title, artist, palette, (idx % 6) as 0 | 1 | 2 | 3 | 4 | 5),
          dominantColor: palette[2],
          secondaryColor: palette[0],
          favorite: false,
          playCount: 0,
          dateAddedIso: new Date().toISOString(),
          audioUrl: objectUrl,
          lyrics: [],
        });
      });

      if (imported.length > 0) {
        setTracks((prev) => [...imported, ...prev]);
        showToast(
          imported.length === 1
            ? `Added “${imported[0].title}”`
            : `Added ${imported.length} songs to Library`
        );
      }
    },
    [showToast]
  );

  // Create New Playlist
  const handleCreatePlaylist = useCallback(() => {
    const trimmed = newPlaylistName.trim();
    if (!trimmed) return;
    const paletteOptions: [string, string][] = [
      ['#7A1C30', '#FA2D48'],
      ['#154261', '#64D2FF'],
      ['#3D1F5C', '#BF5AF2'],
      ['#1A4F33', '#30D158'],
    ];
    const colors = paletteOptions[playlists.length % paletteOptions.length];
    const created: AuricPlaylist = {
      id: `pl-${Date.now()}`,
      name: trimmed,
      description: 'Personal playlist',
      coverColors: colors,
      trackIds: newPlaylistTrackIds.length > 0 ? newPlaylistTrackIds : [tracks[0].id],
    };
    setPlaylists((prev) => [...prev, created]);
    setNewPlaylistName('');
    setNewPlaylistTrackIds([]);
    setIsNewPlaylistOpen(false);
    setActiveTab('library');
    setLibraryView({ type: 'playlistDetail', playlistId: created.id });
    showToast(`Created “${trimmed}”`);
  }, [newPlaylistName, newPlaylistTrackIds, playlists.length, tracks, showToast]);

  // Navigation Jump Helpers
  const navigateToAlbum = useCallback((albumName: string) => {
    setActiveTab('library');
    setLibraryView({ type: 'albumDetail', albumName });
  }, []);

  const navigateToArtist = useCallback((artistName: string) => {
    const primary = artistName.split('&')[0].trim();
    setActiveTab('library');
    setLibraryView({ type: 'artistDetail', artistName: primary });
  }, []);

  const navigateToPlaylist = useCallback((playlistId: string) => {
    setActiveTab('library');
    setLibraryView({ type: 'playlistDetail', playlistId });
  }, []);

  // Scroll listener for dynamic Liquid Glass minimization
  const handleMainScroll = (e: React.UIEvent<HTMLDivElement>) => {
    const top = e.currentTarget.scrollTop;
    const delta = top - lastScrollTopRef.current;
    if (top > 72 && delta > 14) {
      setIsNavMinimized(true);
    } else if (delta < -10 || top < 28) {
      setIsNavMinimized(false);
    }
    lastScrollTopRef.current = top;
  };

  // Search Results
  const searchResults = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) {
      return { songs: [], albums: [], artists: [], lyricMatches: [] };
    }

    const matchedSongs = tracks.filter(
      (t) =>
        t.title.toLowerCase().includes(q) ||
        t.artist.toLowerCase().includes(q) ||
        t.album.toLowerCase().includes(q) ||
        t.genre.toLowerCase().includes(q) ||
        (q === 'favorites' && t.favorite) ||
        (q === 'lossless' && t.sampleRateHz >= 48000)
    );

    const matchedAlbums = albums.filter(
      (a) =>
        a.name.toLowerCase().includes(q) ||
        a.artist.toLowerCase().includes(q) ||
        a.genre.toLowerCase().includes(q)
    );

    const matchedArtists = artists.filter((ar) =>
      ar.name.toLowerCase().includes(q)
    );

    const lyricMatches: { track: AuricTrack; line: LyricLine }[] = [];
    tracks.forEach((t) => {
      t.lyrics.forEach((line) => {
        if (
          line.text.toLowerCase().includes(q) ||
          line.translatedText?.toLowerCase().includes(q)
        ) {
          lyricMatches.push({ track: t, line });
        }
      });
    });

    return {
      songs: matchedSongs,
      albums: matchedAlbums,
      artists: matchedArtists,
      lyricMatches,
    };
  }, [searchQuery, tracks, albums, artists]);

  // Reusable Clean Apple Music Song Row
  const renderSongRow = (
    track: AuricTrack,
    list: AuricTrack[],
    idx: number,
    options?: { showTrackNumber?: boolean }
  ) => {
    const isCurrent = currentTrack?.id === track.id;
    return (
      <div
        key={`${track.id}-${idx}`}
        className={`flex items-center gap-3.5 px-4 py-2.5 transition-colors group ${tokens.hoverBg} ${tokens.activeBg}`}
      >
        <button
          type="button"
          onClick={() => playQueue(list, idx, false)}
          className="flex items-center gap-3.5 min-w-0 flex-1 text-left"
        >
          {options?.showTrackNumber ? (
            <span
              className="w-6 text-center text-[14px] font-medium tabular-nums shrink-0"
              style={{
                color: isCurrent ? tokens.accentHex : tokens.textSecondary,
              }}
            >
              {track.trackNumber}
            </span>
          ) : (
            <div className="relative w-12 h-12 rounded-[9px] overflow-hidden shrink-0 apple-artwork-border">
              <img
                src={track.coverUrl}
                alt={track.title}
                className="w-full h-full object-cover"
              />
              {isCurrent && (
                <div className="absolute inset-0 bg-black/40 flex items-center justify-center">
                  {isPlaying ? (
                    <Pause className="w-4 h-4 text-white fill-current" />
                  ) : (
                    <Play className="w-4 h-4 text-white fill-current ml-0.5" />
                  )}
                </div>
              )}
            </div>
          )}

          <div className="min-w-0 flex-1">
            <p
              className="text-[16px] font-medium truncate tracking-[-0.012em]"
              style={{
                color: isCurrent ? tokens.accentHex : tokens.textPrimary,
              }}
            >
              {track.title}
            </p>
            <p
              className="text-[13.5px] truncate mt-0.5"
              style={{ color: tokens.textSecondary }}
            >
              {track.artist}
            </p>
          </div>
        </button>

        <div className="flex items-center gap-1 shrink-0">
          {options?.showTrackNumber && (
            <span
              className="text-[13px] tabular-nums mr-1.5"
              style={{ color: tokens.textMuted }}
            >
              {formatTime(track.durationSec)}
            </span>
          )}
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              handleToggleFavorite(track.id);
            }}
            aria-label={track.favorite ? 'Unfavorite song' : 'Favorite song'}
            className="w-9 h-9 rounded-full flex items-center justify-center transition-transform active:scale-90"
          >
            <Heart
              className={`w-[17px] h-[17px] ${
                track.favorite ? 'fill-[#FA2D48] text-[#FA2D48]' : ''
              }`}
              style={track.favorite ? undefined : { color: tokens.textMuted }}
            />
          </button>
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              setContextTrack(track);
            }}
            aria-label="Song options"
            className="w-9 h-9 rounded-full flex items-center justify-center transition-colors"
            style={{ color: tokens.textSecondary }}
          >
            <MoreHorizontal className="w-[18px] h-[18px]" />
          </button>
        </div>
      </div>
    );
  };

  // Profile / Account Header Button
  const renderProfileButton = () => (
    <div className="relative">
      <button
        type="button"
        onClick={(e) => {
          e.stopPropagation();
          setIsAccountOpen((prev) => !prev);
        }}
        aria-label="Account & Quick Options"
        className={`w-[38px] h-[38px] rounded-full flex items-center justify-center transition-transform active:scale-92 ${tokens.glassControlClass}`}
        style={{ color: tokens.accentHex }}
      >
        <User className="w-[18px] h-[18px]" />
      </button>

      {isAccountOpen && (
        <div
          onClick={(e) => e.stopPropagation()}
          className={`absolute right-0 top-12 z-50 w-[252px] rounded-[24px] p-2 animate-popover ${tokens.glassPopoverClass}`}
        >
          <div className="px-3 py-2.5 flex items-center gap-3">
            <div
              className="w-10 h-10 rounded-full flex items-center justify-center text-white font-bold text-[15px] shrink-0"
              style={{
                background: 'linear-gradient(135deg, #FA2D48 0%, #FF6B81 100%)',
              }}
            >
              A
            </div>
            <div className="min-w-0">
              <p
                className="text-[15px] font-bold truncate"
                style={{ color: tokens.textPrimary }}
              >
                Auric Listener
              </p>
              <p className="text-[12.5px]" style={{ color: tokens.textSecondary }}>
                {tracks.length} Songs · {albums.length} Albums
              </p>
            </div>
          </div>

          <div
            className="h-[0.5px] my-1 mx-2"
            style={{ backgroundColor: tokens.separator }}
          />

          <button
            type="button"
            onClick={() => {
              updateSettings({
                themeMode:
                  settings.themeMode === 'appleDark' ? 'appleLight' : 'appleDark',
              });
            }}
            className={`w-full flex items-center justify-between px-3 py-2.5 rounded-[14px] text-[14.5px] font-medium transition-colors ${tokens.hoverBg}`}
            style={{ color: tokens.textPrimary }}
          >
            <span className="flex items-center gap-2.5">
              {settings.themeMode === 'appleDark' ? (
                <Sun className="w-[17px] h-[17px]" style={{ color: tokens.accentHex }} />
              ) : (
                <Moon className="w-[17px] h-[17px]" style={{ color: tokens.accentHex }} />
              )}
              {settings.themeMode === 'appleDark' ? 'Light Mode' : 'Dark Mode'}
            </span>
          </button>

          <button
            type="button"
            onClick={() => {
              setIsAccountOpen(false);
              fileInputRef.current?.click();
            }}
            className={`w-full flex items-center gap-2.5 px-3 py-2.5 rounded-[14px] text-[14.5px] font-medium transition-colors ${tokens.hoverBg}`}
            style={{ color: tokens.textPrimary }}
          >
            <FolderPlus className="w-[17px] h-[17px]" style={{ color: tokens.accentHex }} />
            Import Local Music
          </button>

          <button
            type="button"
            onClick={() => {
              setIsAccountOpen(false);
              setIsEqOpen(true);
            }}
            className={`w-full flex items-center gap-2.5 px-3 py-2.5 rounded-[14px] text-[14.5px] font-medium transition-colors ${tokens.hoverBg}`}
            style={{ color: tokens.textPrimary }}
          >
            <Sliders className="w-[17px] h-[17px]" style={{ color: tokens.accentHex }} />
            Equalizer
          </button>

          <button
            type="button"
            onClick={() => {
              setIsAccountOpen(false);
              setActiveTab('settings');
            }}
            className={`w-full flex items-center gap-2.5 px-3 py-2.5 rounded-[14px] text-[14.5px] font-medium transition-colors ${tokens.hoverBg}`}
            style={{ color: tokens.textPrimary }}
          >
            <Settings className="w-[17px] h-[17px]" style={{ color: tokens.accentHex }} />
            Settings
          </button>
        </div>
      )}
    </div>
  );

  // =========================================================================
  // TAB 1: HOME (PURE MUSIC-FIRST EDITORIAL EXPERIENCE)
  // =========================================================================
  const renderHome = () => (
    <div className="max-w-5xl mx-auto space-y-9 pb-14 animate-fade-in">
      {/* Large Title Header */}
      <div className="flex items-center justify-between pt-2">
        <h1
          className="text-[34px] sm:text-[38px] font-bold tracking-[-0.03em] leading-none"
          style={{ color: tokens.textPrimary }}
        >
          Home
        </h1>
        {renderProfileButton()}
      </div>

      {/* Top Picks for You — Lush Apple Music Editorial Carousel */}
      <section className="space-y-3.5">
        <h2
          className="text-[22px] font-bold tracking-[-0.022em]"
          style={{ color: tokens.textPrimary }}
        >
          Top Picks for You
        </h2>
        <div className="flex gap-4 overflow-x-auto no-scrollbar pb-2 -mx-4 px-4 sm:mx-0 sm:px-0">
          {albums.slice(0, 5).map((album, idx) => (
            <div
              key={album.name}
              onClick={() => navigateToAlbum(album.name)}
              role="button"
              tabIndex={0}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') {
                  e.preventDefault();
                  navigateToAlbum(album.name);
                }
              }}
              className="w-[258px] sm:w-[276px] shrink-0 rounded-[20px] overflow-hidden cursor-pointer group transition-transform duration-300 active:scale-[0.98]"
              style={{
                backgroundColor: tokens.bgCard,
                boxShadow: tokens.isLight
                  ? '0 8px 24px rgba(0,0,0,0.08), inset 0 0 0 0.5px rgba(0,0,0,0.06)'
                  : '0 14px 34px rgba(0,0,0,0.45), inset 0 0 0 0.5px rgba(255,255,255,0.08)',
              }}
            >
              <div className="px-4 pt-3 pb-2">
                <p
                  className="text-[11.5px] font-semibold tracking-tight"
                  style={{ color: tokens.textSecondary }}
                >
                  {idx === 0
                    ? 'Featured Album'
                    : idx === 1
                    ? 'New & Essential'
                    : album.genre}
                </p>
              </div>
              <div className="relative aspect-square w-full overflow-hidden">
                <img
                  src={album.coverUrl}
                  alt={album.name}
                  className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-[1.03]"
                />
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    playQueue(album.tracks, 0, false);
                  }}
                  aria-label={`Play ${album.name}`}
                  className="absolute right-3.5 bottom-3.5 w-11 h-11 rounded-full liquid-glass-control-dark text-white flex items-center justify-center transition-transform hover:scale-105 active:scale-92"
                >
                  <Play className="w-5 h-5 fill-current ml-0.5" />
                </button>
              </div>
              <div className="px-4 py-3.5">
                <p
                  className="text-[16px] font-bold truncate tracking-[-0.015em]"
                  style={{ color: tokens.textPrimary }}
                >
                  {album.name}
                </p>
                <p
                  className="text-[13.5px] truncate mt-0.5"
                  style={{ color: tokens.textSecondary }}
                >
                  {album.artist}
                </p>
              </div>
            </div>
          ))}
        </div>
      </section>

      {/* Recently Played — Square Artwork Row */}
      <section className="space-y-3.5">
        <div className="flex items-center justify-between">
          <h2
            className="text-[22px] font-bold tracking-[-0.022em]"
            style={{ color: tokens.textPrimary }}
          >
            Recently Played
          </h2>
          <button
            type="button"
            onClick={() => {
              setActiveTab('library');
              setLibraryView({ type: 'songs' });
            }}
            className="inline-flex items-center gap-0.5 text-[15px] font-medium"
            style={{ color: tokens.accentHex }}
          >
            See All
            <ChevronRight className="w-4 h-4" />
          </button>
        </div>

        <div className="flex gap-4 overflow-x-auto no-scrollbar pb-1 -mx-4 px-4 sm:mx-0 sm:px-0">
          {recentlyPlayedTracks.slice(0, 7).map((track, idx) => (
            <button
              key={track.id}
              type="button"
              onClick={() => playQueue(recentlyPlayedTracks, idx, false)}
              className="w-[152px] sm:w-[168px] shrink-0 text-left group active:scale-[0.97] transition-transform"
            >
              <div className="relative aspect-square w-full rounded-[14px] overflow-hidden apple-artwork-border shadow-md mb-2.5">
                <img
                  src={track.coverUrl}
                  alt={track.title}
                  className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-[1.04]"
                />
                {currentTrack?.id === track.id && (
                  <div className="absolute right-2.5 bottom-2.5 w-8 h-8 rounded-full liquid-glass-control-dark text-white flex items-center justify-center">
                    {isPlaying ? (
                      <Pause className="w-3.5 h-3.5 fill-current" />
                    ) : (
                      <Play className="w-3.5 h-3.5 fill-current ml-0.5" />
                    )}
                  </div>
                )}
              </div>
              <p
                className="text-[14.5px] font-semibold truncate tracking-[-0.01em]"
                style={{ color: tokens.textPrimary }}
              >
                {track.title}
              </p>
              <p
                className="text-[13px] truncate mt-0.5"
                style={{ color: tokens.textSecondary }}
              >
                {track.artist}
              </p>
            </button>
          ))}
        </div>
      </section>

      {/* Made for You — Playlists */}
      <section className="space-y-3.5">
        <div className="flex items-center justify-between">
          <h2
            className="text-[22px] font-bold tracking-[-0.022em]"
            style={{ color: tokens.textPrimary }}
          >
            Playlists
          </h2>
          <button
            type="button"
            onClick={() => {
              setActiveTab('library');
              setLibraryView({ type: 'playlists' });
            }}
            className="inline-flex items-center gap-0.5 text-[15px] font-medium"
            style={{ color: tokens.accentHex }}
          >
            See All
            <ChevronRight className="w-4 h-4" />
          </button>
        </div>

        <div className="flex gap-4 overflow-x-auto no-scrollbar pb-1 -mx-4 px-4 sm:mx-0 sm:px-0">
          {playlists.map((pl) => {
            const plTracks = evaluateSmartPlaylist(pl, tracks);
            return (
              <button
                key={pl.id}
                type="button"
                onClick={() => navigateToPlaylist(pl.id)}
                className="w-[168px] sm:w-[184px] shrink-0 text-left group active:scale-[0.97] transition-transform"
              >
                <div
                  className="relative aspect-square w-full rounded-[16px] overflow-hidden p-4 flex flex-col justify-between apple-artwork-border shadow-md mb-2.5"
                  style={{
                    background: `linear-gradient(140deg, ${pl.coverColors[0]} 0%, ${pl.coverColors[1]} 100%)`,
                  }}
                >
                  <div className="flex items-center justify-between">
                    <Music className="w-5 h-5 text-white/75" />
                    <span className="text-[11px] font-semibold text-white/75">
                      {plTracks.length} songs
                    </span>
                  </div>
                  <p className="text-[20px] font-bold text-white leading-tight tracking-[-0.02em]">
                    {pl.name}
                  </p>
                </div>
                <p
                  className="text-[14.5px] font-semibold truncate"
                  style={{ color: tokens.textPrimary }}
                >
                  {pl.name}
                </p>
                <p
                  className="text-[12.5px] truncate mt-0.5"
                  style={{ color: tokens.textSecondary }}
                >
                  {pl.description}
                </p>
              </button>
            );
          })}
        </div>
      </section>

      {/* Favorite Songs — Clean Inset List */}
      {favoriteTracks.length > 0 && (
        <section className="space-y-3">
          <div className="flex items-center justify-between">
            <h2
              className="text-[22px] font-bold tracking-[-0.022em]"
              style={{ color: tokens.textPrimary }}
            >
              Favorite Songs
            </h2>
            <button
              type="button"
              onClick={() => playQueue(favoriteTracks, 0, false)}
              className="inline-flex items-center gap-1.5 text-[14.5px] font-semibold"
              style={{ color: tokens.accentHex }}
            >
              <Play className="w-3.5 h-3.5 fill-current" />
              Play
            </button>
          </div>
          <MornyeCardGroup tokens={tokens} insetDivider>
            {favoriteTracks
              .slice(0, 5)
              .map((track, idx) => renderSongRow(track, favoriteTracks, idx))}
          </MornyeCardGroup>
        </section>
      )}

      {/* Artists — Circular Portraits */}
      <section className="space-y-3.5">
        <h2
          className="text-[22px] font-bold tracking-[-0.022em]"
          style={{ color: tokens.textPrimary }}
        >
          Artists
        </h2>
        <div className="flex gap-5 overflow-x-auto no-scrollbar pb-1 -mx-4 px-4 sm:mx-0 sm:px-0">
          {artists.map((artist) => (
            <button
              key={artist.name}
              type="button"
              onClick={() => navigateToArtist(artist.name)}
              className="w-[104px] sm:w-[116px] shrink-0 text-center group active:scale-[0.96] transition-transform"
            >
              <div className="w-[104px] h-[104px] sm:w-[116px] sm:h-[116px] rounded-full overflow-hidden apple-artwork-border shadow-md mb-2.5 mx-auto">
                <img
                  src={artist.coverUrl}
                  alt={artist.name}
                  className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-105"
                />
              </div>
              <p
                className="text-[14px] font-medium truncate"
                style={{ color: tokens.textPrimary }}
              >
                {artist.name}
              </p>
            </button>
          ))}
        </div>
      </section>
    </div>
  );

  // =========================================================================
  // TAB 2: LIBRARY & DETAIL PAGES (ALBUMS, ARTISTS, PLAYLISTS, SONGS)
  // =========================================================================
  const renderLibrary = () => {
    // Album Detail Page
    if (libraryView.type === 'albumDetail') {
      const album = albums.find((a) => a.name === libraryView.albumName);
      if (!album) {
        return (
          <div className="max-w-3xl mx-auto py-8">
            <MornyePageHeader
              title="Album"
              backLabel="Library"
              onBack={() => setLibraryView({ type: 'root' })}
              tokens={tokens}
            />
          </div>
        );
      }
      const isPinned = pinnedAlbums.includes(album.name);
      return (
        <div className="max-w-3xl mx-auto pb-16 animate-fade-in">
          <div className="flex items-center justify-between pt-2 pb-4">
            <AppleHeaderActionButton
              label="Library"
              onClick={() => setLibraryView({ type: 'root' })}
              tokens={tokens}
            />
            <AppleHeaderActionButton
              label={isPinned ? 'Pinned' : 'Pin'}
              icon={<Pin className={`w-4 h-4 ${isPinned ? 'fill-current' : ''}`} />}
              variant={isPinned ? 'accent' : 'subtle'}
              onClick={() => handleTogglePinAlbum(album.name)}
              tokens={tokens}
            />
          </div>

          {/* Centered Apple Music Album Hero */}
          <div className="flex flex-col items-center text-center mb-7">
            <div className="w-[232px] h-[232px] sm:w-[260px] sm:h-[260px] rounded-[16px] overflow-hidden apple-artwork-border shadow-[0_22px_50px_rgba(0,0,0,0.42)] mb-5">
              <img
                src={album.coverUrl}
                alt={album.name}
                className="w-full h-full object-cover"
              />
            </div>

            <h1
              className="text-[25px] sm:text-[28px] font-bold tracking-[-0.025em] leading-tight"
              style={{ color: tokens.textPrimary }}
            >
              {album.name}
            </h1>
            <button
              type="button"
              onClick={() => navigateToArtist(album.artist)}
              className="text-[19px] font-medium mt-1 hover:underline"
              style={{ color: tokens.accentHex }}
            >
              {album.artist}
            </button>
            <div
              className="flex items-center justify-center gap-2 text-[12.5px] font-medium mt-1.5"
              style={{ color: tokens.textSecondary }}
            >
              <span>{album.genre}</span>
              <span>·</span>
              <span>{album.year}</span>
              {settings.audioQuality !== 'highEfficiency' && (
                <>
                  <span>·</span>
                  <span>
                    {album.isHiRes && settings.audioQuality === 'hiResLossless'
                      ? 'Hi-Res Lossless'
                      : 'Lossless'}
                  </span>
                </>
              )}
            </div>

            <div className="grid grid-cols-2 gap-3 w-full max-w-[340px] mt-5">
              <button
                type="button"
                onClick={() => playQueue(album.tracks, 0, false)}
                style={{
                  backgroundColor: tokens.bgCard,
                  color: tokens.accentHex,
                  boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
                }}
                className="h-[46px] rounded-[14px] font-semibold text-[16px] flex items-center justify-center gap-2 transition-transform active:scale-[0.97]"
              >
                <Play className="w-[18px] h-[18px] fill-current" />
                Play
              </button>
              <button
                type="button"
                onClick={() => playQueue(album.tracks, 0, true)}
                style={{
                  backgroundColor: tokens.bgCard,
                  color: tokens.accentHex,
                  boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
                }}
                className="h-[46px] rounded-[14px] font-semibold text-[16px] flex items-center justify-center gap-2 transition-transform active:scale-[0.97]"
              >
                <Shuffle className="w-[17px] h-[17px]" />
                Shuffle
              </button>
            </div>
          </div>

          <MornyeCardGroup tokens={tokens}>
            {album.tracks.map((track, idx) =>
              renderSongRow(track, album.tracks, idx, { showTrackNumber: true })
            )}
          </MornyeCardGroup>

          <p
            className="text-[13px] text-center mt-5"
            style={{ color: tokens.textMuted }}
          >
            {album.tracks.length}{' '}
            {album.tracks.length === 1 ? 'song' : 'songs'} ·{' '}
            {Math.round(
              album.tracks.reduce((sum, t) => sum + t.durationSec, 0) / 60
            )}{' '}
            minutes
          </p>
        </div>
      );
    }

    // Artist Detail Page
    if (libraryView.type === 'artistDetail') {
      const artist =
        artists.find(
          (a) => a.name.toLowerCase() === libraryView.artistName.toLowerCase()
        ) ??
        artists.find((a) =>
          a.name.toLowerCase().includes(libraryView.artistName.toLowerCase())
        );

      if (!artist) {
        return (
          <div className="max-w-3xl mx-auto py-8">
            <MornyePageHeader
              title={libraryView.artistName}
              backLabel="Library"
              onBack={() => setLibraryView({ type: 'root' })}
              tokens={tokens}
            />
          </div>
        );
      }

      return (
        <div className="max-w-4xl mx-auto pb-16 space-y-8 animate-fade-in">
          <div className="pt-2">
            <AppleHeaderActionButton
              label="Library"
              onClick={() => setLibraryView({ type: 'root' })}
              tokens={tokens}
            />
          </div>

          <div className="flex flex-col items-center text-center">
            <div className="w-36 h-36 sm:w-44 sm:h-44 rounded-full overflow-hidden apple-artwork-border shadow-xl mb-4">
              <img
                src={artist.coverUrl}
                alt={artist.name}
                className="w-full h-full object-cover"
              />
            </div>
            <h1
              className="text-[30px] sm:text-[34px] font-bold tracking-[-0.028em]"
              style={{ color: tokens.textPrimary }}
            >
              {artist.name}
            </h1>
            <div className="flex items-center gap-3 mt-4">
              <AppleHeaderActionButton
                label="Play"
                icon={<Play className="w-4 h-4 fill-current" />}
                variant="solid"
                onClick={() => playQueue(artist.tracks, 0, false)}
                tokens={tokens}
              />
              <AppleHeaderActionButton
                label="Shuffle"
                icon={<Shuffle className="w-4 h-4" />}
                variant="accent"
                onClick={() => playQueue(artist.tracks, 0, true)}
                tokens={tokens}
              />
            </div>
          </div>

          {artist.albums.length > 0 && (
            <section className="space-y-3">
              <h2
                className="text-[20px] font-bold tracking-[-0.02em]"
                style={{ color: tokens.textPrimary }}
              >
                Albums
              </h2>
              <div className="grid grid-cols-2 sm:grid-cols-3 gap-4">
                {artist.albums.map((album) => (
                  <button
                    key={album.name}
                    type="button"
                    onClick={() => navigateToAlbum(album.name)}
                    className="text-left group"
                  >
                    <div className="aspect-square w-full rounded-[14px] overflow-hidden apple-artwork-border shadow-md mb-2">
                      <img
                        src={album.coverUrl}
                        alt={album.name}
                        className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-105"
                      />
                    </div>
                    <p
                      className="text-[14.5px] font-semibold truncate"
                      style={{ color: tokens.textPrimary }}
                    >
                      {album.name}
                    </p>
                    <p
                      className="text-[13px]"
                      style={{ color: tokens.textSecondary }}
                    >
                      {album.year}
                    </p>
                  </button>
                ))}
              </div>
            </section>
          )}

          <section className="space-y-3">
            <h2
              className="text-[20px] font-bold tracking-[-0.02em]"
              style={{ color: tokens.textPrimary }}
            >
              Songs
            </h2>
            <MornyeCardGroup tokens={tokens} insetDivider>
              {artist.tracks.map((track, idx) =>
                renderSongRow(track, artist.tracks, idx)
              )}
            </MornyeCardGroup>
          </section>
        </div>
      );
    }

    // Playlist Detail Page
    if (libraryView.type === 'playlistDetail') {
      const playlist = playlists.find((p) => p.id === libraryView.playlistId);
      if (!playlist) {
        return (
          <div className="max-w-3xl mx-auto py-8">
            <MornyePageHeader
              title="Playlist"
              backLabel="Library"
              onBack={() => setLibraryView({ type: 'root' })}
              tokens={tokens}
            />
          </div>
        );
      }
      const plTracks = evaluateSmartPlaylist(playlist, tracks);

      return (
        <div className="max-w-3xl mx-auto pb-16 animate-fade-in">
          <div className="pt-2 pb-4">
            <AppleHeaderActionButton
              label="Playlists"
              onClick={() => setLibraryView({ type: 'playlists' })}
              tokens={tokens}
            />
          </div>

          <div className="flex flex-col items-center text-center mb-7">
            <div
              className="w-[224px] h-[224px] rounded-[20px] p-6 flex flex-col justify-between apple-artwork-border shadow-[0_22px_50px_rgba(0,0,0,0.42)] mb-5 text-left"
              style={{
                background: `linear-gradient(140deg, ${playlist.coverColors[0]} 0%, ${playlist.coverColors[1]} 100%)`,
              }}
            >
              <Music className="w-7 h-7 text-white/80" />
              <p className="text-[24px] font-bold text-white leading-tight tracking-[-0.02em]">
                {playlist.name}
              </p>
            </div>

            <h1
              className="text-[26px] font-bold tracking-[-0.024em]"
              style={{ color: tokens.textPrimary }}
            >
              {playlist.name}
            </h1>
            <p
              className="text-[14px] mt-1 max-w-md"
              style={{ color: tokens.textSecondary }}
            >
              {playlist.description}
            </p>

            <div className="grid grid-cols-2 gap-3 w-full max-w-[340px] mt-5">
              <button
                type="button"
                onClick={() => playQueue(plTracks, 0, false)}
                disabled={plTracks.length === 0}
                style={{
                  backgroundColor: tokens.bgCard,
                  color: tokens.accentHex,
                  boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
                }}
                className="h-[46px] rounded-[14px] font-semibold text-[16px] flex items-center justify-center gap-2 transition-transform active:scale-[0.97] disabled:opacity-40"
              >
                <Play className="w-[18px] h-[18px] fill-current" />
                Play
              </button>
              <button
                type="button"
                onClick={() => playQueue(plTracks, 0, true)}
                disabled={plTracks.length === 0}
                style={{
                  backgroundColor: tokens.bgCard,
                  color: tokens.accentHex,
                  boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
                }}
                className="h-[46px] rounded-[14px] font-semibold text-[16px] flex items-center justify-center gap-2 transition-transform active:scale-[0.97] disabled:opacity-40"
              >
                <Shuffle className="w-[17px] h-[17px]" />
                Shuffle
              </button>
            </div>
          </div>

          {plTracks.length === 0 ? (
            <div className="py-12 text-center" style={{ color: tokens.textSecondary }}>
              No songs in this playlist yet.
            </div>
          ) : (
            <MornyeCardGroup tokens={tokens} insetDivider>
              {plTracks.map((track, idx) => renderSongRow(track, plTracks, idx))}
            </MornyeCardGroup>
          )}
        </div>
      );
    }

    // Category Subviews
    if (libraryView.type === 'playlists') {
      return (
        <div className="max-w-4xl mx-auto pb-16 animate-fade-in">
          <MornyePageHeader
            title="Playlists"
            backLabel="Library"
            onBack={() => setLibraryView({ type: 'root' })}
            rightSlot={
              <AppleHeaderActionButton
                label="New"
                icon={<Plus className="w-4 h-4" />}
                variant="accent"
                onClick={() => setIsNewPlaylistOpen(true)}
                tokens={tokens}
              />
            }
            tokens={tokens}
          />
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
            {playlists.map((pl) => {
              const plTracks = evaluateSmartPlaylist(pl, tracks);
              return (
                <button
                  key={pl.id}
                  type="button"
                  onClick={() => navigateToPlaylist(pl.id)}
                  className="text-left group active:scale-[0.97] transition-transform"
                >
                  <div
                    className="aspect-square w-full rounded-[16px] p-4 flex flex-col justify-between apple-artwork-border shadow-md mb-2"
                    style={{
                      background: `linear-gradient(140deg, ${pl.coverColors[0]} 0%, ${pl.coverColors[1]} 100%)`,
                    }}
                  >
                    <Music className="w-5 h-5 text-white/75" />
                    <p className="text-[18px] font-bold text-white leading-tight">
                      {pl.name}
                    </p>
                  </div>
                  <p
                    className="text-[14.5px] font-semibold truncate"
                    style={{ color: tokens.textPrimary }}
                  >
                    {pl.name}
                  </p>
                  <p
                    className="text-[12.5px]"
                    style={{ color: tokens.textSecondary }}
                  >
                    {plTracks.length} songs
                  </p>
                </button>
              );
            })}
          </div>
        </div>
      );
    }

    if (libraryView.type === 'artists') {
      return (
        <div className="max-w-3xl mx-auto pb-16 animate-fade-in">
          <MornyePageHeader
            title="Artists"
            backLabel="Library"
            onBack={() => setLibraryView({ type: 'root' })}
            tokens={tokens}
          />
          <MornyeCardGroup tokens={tokens} insetDivider>
            {artists.map((artist) => (
              <button
                key={artist.name}
                type="button"
                onClick={() => navigateToArtist(artist.name)}
                className={`w-full flex items-center justify-between gap-3 px-4 py-3 text-left transition-colors ${tokens.hoverBg}`}
              >
                <div className="flex items-center gap-3.5 min-w-0">
                  <img
                    src={artist.coverUrl}
                    alt={artist.name}
                    className="w-11 h-11 rounded-full object-cover apple-artwork-border shrink-0"
                  />
                  <div className="min-w-0">
                    <p
                      className="text-[16px] font-medium truncate"
                      style={{ color: tokens.textPrimary }}
                    >
                      {artist.name}
                    </p>
                    <p
                      className="text-[12.5px]"
                      style={{ color: tokens.textSecondary }}
                    >
                      {artist.albums.length}{' '}
                      {artist.albums.length === 1 ? 'album' : 'albums'} ·{' '}
                      {artist.tracks.length} songs
                    </p>
                  </div>
                </div>
                <ChevronRight
                  className="w-[17px] h-[17px] opacity-45 shrink-0"
                  style={{ color: tokens.textSecondary }}
                />
              </button>
            ))}
          </MornyeCardGroup>
        </div>
      );
    }

    if (libraryView.type === 'albums') {
      return (
        <div className="max-w-5xl mx-auto pb-16 animate-fade-in">
          <MornyePageHeader
            title="Albums"
            backLabel="Library"
            onBack={() => setLibraryView({ type: 'root' })}
            tokens={tokens}
          />
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4 sm:gap-5">
            {albums.map((album) => (
              <button
                key={album.name}
                type="button"
                onClick={() => navigateToAlbum(album.name)}
                className="text-left group active:scale-[0.97] transition-transform"
              >
                <div className="aspect-square w-full rounded-[14px] overflow-hidden apple-artwork-border shadow-md mb-2.5">
                  <img
                    src={album.coverUrl}
                    alt={album.name}
                    className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-105"
                  />
                </div>
                <p
                  className="text-[14.5px] font-semibold truncate"
                  style={{ color: tokens.textPrimary }}
                >
                  {album.name}
                </p>
                <p
                  className="text-[13px] truncate mt-0.5"
                  style={{ color: tokens.textSecondary }}
                >
                  {album.artist}
                </p>
              </button>
            ))}
          </div>
        </div>
      );
    }

    if (libraryView.type === 'songs' || libraryView.type === 'favorites') {
      const list = libraryView.type === 'favorites' ? favoriteTracks : tracks;
      const title =
        libraryView.type === 'favorites' ? 'Favorite Songs' : 'Songs';
      return (
        <div className="max-w-3xl mx-auto pb-16 animate-fade-in">
          <MornyePageHeader
            title={title}
            backLabel="Library"
            onBack={() => setLibraryView({ type: 'root' })}
            rightSlot={
              list.length > 0 ? (
                <AppleHeaderActionButton
                  label="Shuffle"
                  icon={<Shuffle className="w-4 h-4" />}
                  variant="accent"
                  onClick={() => playQueue(list, 0, true)}
                  tokens={tokens}
                />
              ) : undefined
            }
            tokens={tokens}
          />
          {list.length === 0 ? (
            <div className="py-16 text-center" style={{ color: tokens.textSecondary }}>
              Tap the heart on any song to keep it here.
            </div>
          ) : (
            <MornyeCardGroup tokens={tokens} insetDivider>
              {list.map((track, idx) => renderSongRow(track, list, idx))}
            </MornyeCardGroup>
          )}
        </div>
      );
    }

    // LIBRARY ROOT
    const pinnedAlbumList = albums.filter((a) => pinnedAlbums.includes(a.name));

    return (
      <div className="max-w-5xl mx-auto space-y-8 pb-14 animate-fade-in">
        {/* Large Title Header */}
        <div className="flex items-center justify-between pt-2">
          <h1
            className="text-[34px] sm:text-[38px] font-bold tracking-[-0.03em] leading-none"
            style={{ color: tokens.textPrimary }}
          >
            Library
          </h1>
          <div className="flex items-center gap-2">
            <AppleHeaderActionButton
              label="Import Music"
              icon={<Plus className="w-[18px] h-[18px]" />}
              variant="accent"
              iconOnly
              onClick={() => fileInputRef.current?.click()}
              tokens={tokens}
            />
            {renderProfileButton()}
          </div>
        </div>

        {/* Pinned Strip */}
        {pinnedAlbumList.length > 0 && (
          <section className="space-y-3">
            <div className="flex items-center gap-1.5">
              <Pin
                className="w-3.5 h-3.5 fill-current"
                style={{ color: tokens.accentHex }}
              />
              <h2
                className="text-[14px] font-semibold tracking-[-0.01em]"
                style={{ color: tokens.textSecondary }}
              >
                Pinned
              </h2>
            </div>
            <div className="flex gap-3.5 overflow-x-auto no-scrollbar pb-1 -mx-4 px-4 sm:mx-0 sm:px-0">
              {pinnedAlbumList.map((album) => (
                <button
                  key={album.name}
                  type="button"
                  onClick={() => navigateToAlbum(album.name)}
                  className="w-[126px] shrink-0 text-left group active:scale-[0.97] transition-transform"
                >
                  <div className="aspect-square w-full rounded-[13px] overflow-hidden apple-artwork-border shadow-sm mb-2">
                    <img
                      src={album.coverUrl}
                      alt={album.name}
                      className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
                    />
                  </div>
                  <p
                    className="text-[13.5px] font-semibold truncate"
                    style={{ color: tokens.textPrimary }}
                  >
                    {album.name}
                  </p>
                  <p
                    className="text-[12px] truncate"
                    style={{ color: tokens.textSecondary }}
                  >
                    {album.artist}
                  </p>
                </button>
              ))}
            </div>
          </section>
        )}

        {/* Clean Apple Music Library Category List */}
        <MornyeCardGroup tokens={tokens} insetDivider>
          <MornyeRow
            icon={<ListMusic className="w-[18px] h-[18px]" />}
            title="Playlists"
            rightText={String(playlists.length)}
            showChevron
            onClick={() => setLibraryView({ type: 'playlists' })}
            tokens={tokens}
          />
          <MornyeRow
            icon={<Users className="w-[18px] h-[18px]" />}
            title="Artists"
            rightText={String(artists.length)}
            showChevron
            onClick={() => setLibraryView({ type: 'artists' })}
            tokens={tokens}
          />
          <MornyeRow
            icon={<Disc className="w-[18px] h-[18px]" />}
            title="Albums"
            rightText={String(albums.length)}
            showChevron
            onClick={() => setLibraryView({ type: 'albums' })}
            tokens={tokens}
          />
          <MornyeRow
            icon={<Music className="w-[18px] h-[18px]" />}
            title="Songs"
            rightText={String(tracks.length)}
            showChevron
            onClick={() => setLibraryView({ type: 'songs' })}
            tokens={tokens}
          />
          <MornyeRow
            icon={<Heart className="w-[18px] h-[18px]" />}
            title="Favorite Songs"
            rightText={String(favoriteTracks.length)}
            showChevron
            onClick={() => setLibraryView({ type: 'favorites' })}
            tokens={tokens}
          />
        </MornyeCardGroup>

        {/* Recently Added — Large Artwork Grid */}
        <section className="space-y-3.5">
          <h2
            className="text-[22px] font-bold tracking-[-0.022em]"
            style={{ color: tokens.textPrimary }}
          >
            Recently Added
          </h2>
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4 sm:gap-5">
            {albums.map((album) => (
              <button
                key={album.name}
                type="button"
                onClick={() => navigateToAlbum(album.name)}
                className="text-left group active:scale-[0.97] transition-transform"
              >
                <div className="aspect-square w-full rounded-[14px] overflow-hidden apple-artwork-border shadow-md mb-2.5">
                  <img
                    src={album.coverUrl}
                    alt={album.name}
                    className="w-full h-full object-cover transition-transform duration-500 group-hover:scale-105"
                  />
                </div>
                <p
                  className="text-[14.5px] font-semibold truncate"
                  style={{ color: tokens.textPrimary }}
                >
                  {album.name}
                </p>
                <p
                  className="text-[13px] truncate mt-0.5"
                  style={{ color: tokens.textSecondary }}
                >
                  {album.artist}
                </p>
              </button>
            ))}
          </div>
        </section>
      </div>
    );
  };

  // =========================================================================
  // TAB 3: SEARCH
  // =========================================================================
  const renderSearch = () => {
    const hasQuery = searchQuery.trim().length > 0;
    const noMatches =
      hasQuery &&
      searchResults.songs.length === 0 &&
      searchResults.albums.length === 0 &&
      searchResults.artists.length === 0 &&
      searchResults.lyricMatches.length === 0;

    return (
      <div className="max-w-4xl mx-auto space-y-6 pb-14 animate-fade-in">
        <div className="flex items-center justify-between pt-2">
          <h1
            className="text-[34px] sm:text-[38px] font-bold tracking-[-0.03em] leading-none"
            style={{ color: tokens.textPrimary }}
          >
            Search
          </h1>
          {renderProfileButton()}
        </div>

        {/* Liquid Glass Search Input */}
        <div
          className={`flex items-center gap-3 px-4 h-[48px] rounded-full ${tokens.glassControlClass}`}
        >
          <Search
            className="w-[18px] h-[18px] shrink-0"
            style={{ color: tokens.textSecondary }}
          />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Artists, Songs, Lyrics, and More"
            className="flex-1 bg-transparent outline-none text-[16px] placeholder:opacity-60"
            style={{ color: tokens.textPrimary }}
          />
          {hasQuery && (
            <button
              type="button"
              onClick={() => setSearchQuery('')}
              aria-label="Clear search"
              className="w-6 h-6 rounded-full flex items-center justify-center"
              style={{
                backgroundColor: tokens.separator,
                color: tokens.textPrimary,
              }}
            >
              <X className="w-3.5 h-3.5" />
            </button>
          )}
        </div>

        {!hasQuery ? (
          <section className="space-y-3.5">
            <h2
              className="text-[20px] font-bold tracking-[-0.02em]"
              style={{ color: tokens.textPrimary }}
            >
              Browse Categories
            </h2>
            <div className="grid grid-cols-2 sm:grid-cols-3 gap-3.5">
              {BROWSE_CATEGORIES.map((cat) => (
                <button
                  key={cat.id}
                  type="button"
                  onClick={() => setSearchQuery(cat.id)}
                  className="h-[108px] sm:h-[120px] rounded-[18px] p-4 flex items-end text-left apple-artwork-border shadow-sm transition-transform active:scale-[0.97] hover:brightness-105"
                  style={{
                    background: `linear-gradient(135deg, ${cat.colors[0]} 0%, ${cat.colors[1]} 100%)`,
                  }}
                >
                  <span className="text-[19px] font-bold text-white tracking-[-0.02em]">
                    {cat.label}
                  </span>
                </button>
              ))}
            </div>
          </section>
        ) : (
          <div className="space-y-6">
            <MornyePillSelector
              fullWidth
              value={searchScope}
              onChange={setSearchScope}
              tokens={tokens}
              options={[
                { id: 'all', label: 'Top Results' },
                { id: 'songs', label: 'Songs' },
                { id: 'albums', label: 'Albums' },
                { id: 'lyrics', label: 'Lyrics' },
              ]}
            />

            {noMatches && (
              <div className="py-16 text-center space-y-1.5">
                <p
                  className="text-[17px] font-semibold"
                  style={{ color: tokens.textPrimary }}
                >
                  No Results
                </p>
                <p
                  className="text-[14px]"
                  style={{ color: tokens.textSecondary }}
                >
                  Try searching for another artist, album, or lyric phrase.
                </p>
              </div>
            )}

            {/* Albums Results */}
            {(searchScope === 'all' || searchScope === 'albums') &&
              searchResults.albums.length > 0 && (
                <section className="space-y-3">
                  <h3
                    className="text-[18px] font-bold"
                    style={{ color: tokens.textPrimary }}
                  >
                    Albums
                  </h3>
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-4">
                    {searchResults.albums.map((album) => (
                      <button
                        key={album.name}
                        type="button"
                        onClick={() => navigateToAlbum(album.name)}
                        className="text-left group"
                      >
                        <div className="aspect-square rounded-[14px] overflow-hidden apple-artwork-border shadow-md mb-2">
                          <img
                            src={album.coverUrl}
                            alt={album.name}
                            className="w-full h-full object-cover"
                          />
                        </div>
                        <p
                          className="text-[14px] font-semibold truncate"
                          style={{ color: tokens.textPrimary }}
                        >
                          {album.name}
                        </p>
                        <p
                          className="text-[12.5px] truncate"
                          style={{ color: tokens.textSecondary }}
                        >
                          {album.artist}
                        </p>
                      </button>
                    ))}
                  </div>
                </section>
              )}

            {/* Songs Results */}
            {(searchScope === 'all' || searchScope === 'songs') &&
              searchResults.songs.length > 0 && (
                <section className="space-y-3">
                  <h3
                    className="text-[18px] font-bold"
                    style={{ color: tokens.textPrimary }}
                  >
                    Songs
                  </h3>
                  <MornyeCardGroup tokens={tokens} insetDivider>
                    {searchResults.songs.map((track, idx) =>
                      renderSongRow(track, searchResults.songs, idx)
                    )}
                  </MornyeCardGroup>
                </section>
              )}

            {/* Lyric Matches */}
            {(searchScope === 'all' || searchScope === 'lyrics') &&
              searchResults.lyricMatches.length > 0 && (
                <section className="space-y-3">
                  <h3
                    className="text-[18px] font-bold"
                    style={{ color: tokens.textPrimary }}
                  >
                    Lyrics
                  </h3>
                  <MornyeCardGroup tokens={tokens} insetDivider>
                    {searchResults.lyricMatches.map(({ track, line }, idx) => (
                      <button
                        key={`${track.id}-${line.timeSec}-${idx}`}
                        type="button"
                        onClick={() => {
                          playQueue(tracks, tracks.findIndex((t) => t.id === track.id), false);
                          window.setTimeout(() => handleSeek(line.timeSec), 80);
                          setIsNowPlayingOpen(true);
                        }}
                        className={`w-full flex items-center gap-3.5 px-4 py-3 text-left transition-colors ${tokens.hoverBg}`}
                      >
                        <img
                          src={track.coverUrl}
                          alt={track.title}
                          className="w-11 h-11 rounded-[8px] object-cover apple-artwork-border shrink-0"
                        />
                        <div className="min-w-0 flex-1">
                          <p
                            className="text-[15px] font-semibold line-clamp-1"
                            style={{ color: tokens.textPrimary }}
                          >
                            “{line.text}”
                          </p>
                          <p
                            className="text-[13px] truncate mt-0.5"
                            style={{ color: tokens.textSecondary }}
                          >
                            {track.title} · {track.artist}
                          </p>
                        </div>
                      </button>
                    ))}
                  </MornyeCardGroup>
                </section>
              )}
          </div>
        )}
      </div>
    );
  };

  const navItems: { id: Exclude<MainNavTabId, 'search'>; label: string; icon: React.ReactNode }[] = [
    { id: 'home', label: 'Home', icon: <Home className="w-[21px] h-[21px]" /> },
    { id: 'library', label: 'Library', icon: <Library className="w-[21px] h-[21px]" /> },
    { id: 'settings', label: 'Settings', icon: <Settings className="w-[21px] h-[21px]" /> },
  ];

  const activeNavIcon =
    activeTab === 'home' ? (
      <Home className="w-[21px] h-[21px]" />
    ) : activeTab === 'library' ? (
      <Library className="w-[21px] h-[21px]" />
    ) : activeTab === 'search' ? (
      <Search className="w-[21px] h-[21px]" />
    ) : (
      <Settings className="w-[21px] h-[21px]" />
    );

  return (
    <div
      className="relative h-screen w-screen overflow-hidden flex flex-col"
      style={{ backgroundColor: tokens.bgPrimary, color: tokens.textPrimary }}
      onClick={() => {
        if (isAccountOpen) setIsAccountOpen(false);
      }}
    >
      {/* Hidden Audio Element & Local Music File Picker */}
      <audio ref={audioRef} loop preload="auto" />
      <input
        ref={fileInputRef}
        type="file"
        accept="audio/*"
        multiple
        className="hidden"
        onChange={(e) => {
          handleImportFiles(e.target.files);
          e.target.value = '';
        }}
      />

      {/* Subtle Ambient Artwork Glow (Top Horizon Only, Never Intrusive) */}
      {settings.dynamicArtworkTint && currentTrack && (
        <div
          className="pointer-events-none fixed inset-x-0 top-0 h-[340px] transition-all duration-1000"
          style={{
            opacity: tokens.isLight ? 0.1 : 0.2,
            background: `radial-gradient(ellipse 72% 60% at 50% -15%, ${currentTrack.dominantColor}, transparent 75%)`,
          }}
        />
      )}

      {/* Main Scrollable Viewport */}
      <main
        onScroll={handleMainScroll}
        className="relative z-10 flex-1 overflow-y-auto px-4 sm:px-8 pt-4 pb-44"
      >
        {activeTab === 'home' && renderHome()}
        {activeTab === 'library' && renderLibrary()}
        {activeTab === 'search' && renderSearch()}
        {activeTab === 'settings' && (
          <MornyeSettingsViews
            settings={settings}
            onUpdateSettings={updateSettings}
            onResetAllSettings={() => {
              setSettings(DEFAULT_SETTINGS);
              showToast('Settings reset to defaults');
            }}
            onClearCache={() => {
              clearLyricsCache();
              revokeAllGeneratedAudioUrls();
              loadedTrackIdRef.current = null;
              showToast('Audio and lyrics cache cleared');
            }}
            onTriggerImportFiles={() => fileInputRef.current?.click()}
            onOpenEqualizer={() => setIsEqOpen(true)}
            tokens={tokens}
            libraryStats={libraryStats}
          />
        )}
      </main>

      {/* =====================================================================
          APPLE MUSIC iOS 26 FLOATING LIQUID GLASS MINI PLAYER + NAVIGATION DOCK
         ===================================================================== */}
      <div className="pointer-events-none fixed inset-x-0 bottom-0 z-40 px-4 pb-4 sm:pb-5 flex flex-col items-center gap-2.5">
        {isNavMinimized ? (
          /* Minimized Scroll-Down State: Compact Active Tab Orb + Inline Mini Player */
          <div className="pointer-events-auto w-full max-w-[440px] flex items-center gap-2.5 animate-fade-in">
            <button
              type="button"
              onClick={() => setIsNavMinimized(false)}
              aria-label="Expand navigation bar"
              className={`w-[54px] h-[54px] rounded-full flex items-center justify-center shrink-0 transition-transform active:scale-92 ${tokens.glassNavClass}`}
              style={{ color: tokens.accentHex }}
            >
              {activeNavIcon}
            </button>

            {currentTrack && (
              <div
                onClick={() => setIsNowPlayingOpen(true)}
                role="button"
                tabIndex={0}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') setIsNowPlayingOpen(true);
                }}
                className={`flex-1 h-[54px] rounded-full pl-2 pr-2.5 flex items-center gap-3 min-w-0 cursor-pointer transition-transform active:scale-[0.985] ${tokens.glassMiniClass}`}
              >
                <img
                  src={currentTrack.coverUrl}
                  alt={currentTrack.title}
                  className="w-10 h-10 rounded-full object-cover apple-artwork-border shrink-0"
                />
                <div className="min-w-0 flex-1">
                  <p
                    className="text-[14.5px] font-semibold truncate leading-tight"
                    style={{ color: tokens.textPrimary }}
                  >
                    {currentTrack.title}
                  </p>
                  <p
                    className="text-[12px] truncate leading-tight mt-0.5"
                    style={{ color: tokens.textSecondary }}
                  >
                    {currentTrack.artist}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    handleTogglePlay();
                  }}
                  aria-label={isPlaying ? 'Pause' : 'Play'}
                  className="w-9 h-9 rounded-full flex items-center justify-center shrink-0 transition-transform active:scale-85"
                  style={{ color: tokens.textPrimary }}
                >
                  {isPlaying ? (
                    <Pause className="w-[19px] h-[19px] fill-current" />
                  ) : (
                    <Play className="w-[19px] h-[19px] fill-current ml-0.5" />
                  )}
                </button>
              </div>
            )}
          </div>
        ) : (
          /* Standard Expanded Floating Liquid Glass Stack */
          <>
            {/* Independent Floating Mini Player Surface */}
            {currentTrack && (
              <div
                onClick={() => setIsNowPlayingOpen(true)}
                role="button"
                tabIndex={0}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') setIsNowPlayingOpen(true);
                }}
                className={`pointer-events-auto relative w-full max-w-[440px] h-[58px] rounded-[29px] pl-2.5 pr-3 flex items-center gap-3 cursor-pointer overflow-hidden transition-transform active:scale-[0.985] ${tokens.glassMiniClass}`}
              >
                <img
                  src={currentTrack.coverUrl}
                  alt={currentTrack.title}
                  className="w-11 h-11 rounded-[11px] object-cover apple-artwork-border shrink-0 shadow-sm"
                />

                <div className="min-w-0 flex-1">
                  <p
                    className="text-[15px] font-semibold truncate leading-tight tracking-[-0.012em]"
                    style={{ color: tokens.textPrimary }}
                  >
                    {currentTrack.title}
                  </p>
                  <p
                    className="text-[12.5px] truncate leading-tight mt-0.5"
                    style={{ color: tokens.textSecondary }}
                  >
                    {currentTrack.artist}
                  </p>
                </div>

                <div className="flex items-center gap-0.5 shrink-0">
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      handleTogglePlay();
                    }}
                    aria-label={isPlaying ? 'Pause' : 'Play'}
                    className="w-10 h-10 rounded-full flex items-center justify-center transition-transform active:scale-85"
                    style={{ color: tokens.textPrimary }}
                  >
                    {isPlaying ? (
                      <Pause className="w-[21px] h-[21px] fill-current" />
                    ) : (
                      <Play className="w-[21px] h-[21px] fill-current ml-0.5" />
                    )}
                  </button>
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      handleNext();
                    }}
                    aria-label="Next song"
                    className="w-10 h-10 rounded-full flex items-center justify-center transition-transform active:scale-85"
                    style={{ color: tokens.textPrimary }}
                  >
                    <SkipForward className="w-[20px] h-[20px] fill-current" />
                  </button>
                </div>

                {/* Hairline Bottom Progress Indicator */}
                <div
                  className="pointer-events-none absolute inset-x-5 bottom-0 h-[2px] rounded-full overflow-hidden"
                  style={{ backgroundColor: tokens.separator }}
                >
                  <div
                    className="h-full transition-all duration-200"
                    style={{
                      width: `${Math.min(
                        100,
                        (currentTimeSec / Math.max(1, currentTrack.durationSec)) * 100
                      )}%`,
                      backgroundColor: tokens.accentHex,
                    }}
                  />
                </div>
              </div>
            )}

            {/* Floating Liquid Glass Tab Bar + Detached Circular Search Island */}
            <nav
              aria-label="Primary Navigation"
              className="pointer-events-auto w-full max-w-[440px] flex items-center justify-center gap-2.5"
            >
              <div
                className={`flex-1 h-[62px] rounded-full p-1.5 flex items-center justify-around ${tokens.glassNavClass}`}
              >
                {navItems.map((item) => {
                  const isActive = activeTab === item.id;
                  return (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => {
                        setActiveTab(item.id);
                        if (item.id === 'library' && activeTab === 'library') {
                          setLibraryView({ type: 'root' });
                        }
                      }}
                      className={`flex-1 h-full rounded-full flex flex-col items-center justify-center gap-0.5 transition-all duration-200 active:scale-95 ${
                        isActive ? tokens.glassLensClass : ''
                      }`}
                      style={{
                        color: isActive ? tokens.accentHex : tokens.textSecondary,
                      }}
                    >
                      {item.icon}
                      <span className="text-[10.5px] font-semibold tracking-[-0.01em] leading-none">
                        {item.label}
                      </span>
                    </button>
                  );
                })}
              </div>

              {/* Detached Circular Search Island (Signature iOS 26 Apple Music) */}
              <button
                type="button"
                onClick={() => setActiveTab('search')}
                aria-label="Search"
                className={`w-[62px] h-[62px] rounded-full flex items-center justify-center shrink-0 transition-transform active:scale-92 ${tokens.glassNavClass}`}
                style={{
                  color:
                    activeTab === 'search' ? tokens.accentHex : tokens.textPrimary,
                }}
              >
                <Search className="w-[23px] h-[23px]" />
              </button>
            </nav>
          </>
        )}
      </div>

      {/* FULL-SCREEN IMMERSIVE NOW PLAYING */}
      {currentTrack && (
        <DualStylePlayerOverlay
          isOpen={isNowPlayingOpen}
          onClose={() => setIsNowPlayingOpen(false)}
          track={currentTrack}
          isPlaying={isPlaying}
          currentTimeSec={currentTimeSec}
          volume={volume}
          isMuted={isMuted}
          shuffle={shuffle}
          repeatMode={repeatMode}
          settings={settings}
          queueTracks={queueTracks}
          historyTracks={historyTracks}
          currentQueueIndex={currentQueueIndex}
          sleepRemainingSec={sleepRemainingSec}
          onTogglePlay={handleTogglePlay}
          onPrev={handlePrev}
          onNext={handleNext}
          onSeek={handleSeek}
          onVolumeChange={(v) => {
            setIsMuted(false);
            setVolume(v);
          }}
          onToggleMute={() => setIsMuted((m) => !m)}
          onToggleFavorite={handleToggleFavorite}
          onToggleShuffle={() => setShuffle((s) => !s)}
          onCycleRepeat={() =>
            setRepeatMode((prev) =>
              prev === 'off' ? 'all' : prev === 'all' ? 'one' : 'off'
            )
          }
          onToggleAutoPlay={() =>
            updateSettings({ autoPlay: !settings.autoPlay })
          }
          onSelectQueueIndex={(idx) => {
            setCurrentQueueIndex(idx);
            loadedTrackIdRef.current = null;
            setIsPlaying(true);
            if (queueTracks[idx]) recordTrackPlayed(queueTracks[idx].id);
          }}
          onMoveQueueItem={handleMoveQueueItem}
          onRemoveQueueItem={handleRemoveQueueItem}
          onClearUpNext={handleClearUpNext}
          onPlayTrackDirect={(tr) => playQueue([tr, ...tracks.filter((t) => t.id !== tr.id)], 0, false)}
          onStartAutoMix={handleStartAutoMix}
          onOpenEqualizer={() => setIsEqOpen(true)}
          onSetSleepTimer={handleSetSleepTimer}
          onUpdateSettings={updateSettings}
          onGoToAlbum={navigateToAlbum}
          onGoToArtist={navigateToArtist}
          onAttachAutomaticLyrics={handleAttachAutomaticLyrics}
        />
      )}

      {/* EQUALIZER SHEET */}
      <EqualizerModal
        isOpen={isEqOpen}
        onClose={() => setIsEqOpen(false)}
        settings={settings}
        onUpdateSettings={updateSettings}
        tokens={tokens}
      />

      {/* TRACK CONTEXT MENU SHEET */}
      {contextTrack && (
        <div
          className="fixed inset-0 z-[100] flex items-end sm:items-center justify-center bg-black/50 backdrop-blur-md p-0 sm:p-4 animate-fade-in"
          onClick={() => setContextTrack(null)}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className={`w-full max-w-[380px] rounded-t-[30px] sm:rounded-[28px] border p-4 pb-6 sm:pb-4 space-y-2 ${tokens.glassSheetClass}`}
          >
            <div className="flex items-center gap-3.5 px-2 pb-2.5 border-b" style={{ borderColor: tokens.separator }}>
              <img
                src={contextTrack.coverUrl}
                alt={contextTrack.title}
                className="w-12 h-12 rounded-[10px] object-cover apple-artwork-border shrink-0"
              />
              <div className="min-w-0 flex-1">
                <p
                  className="text-[16px] font-bold truncate"
                  style={{ color: tokens.textPrimary }}
                >
                  {contextTrack.title}
                </p>
                <p
                  className="text-[13.5px] truncate"
                  style={{ color: tokens.textSecondary }}
                >
                  {contextTrack.artist}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setContextTrack(null)}
                aria-label="Close menu"
                className="w-8 h-8 rounded-full flex items-center justify-center"
                style={{ color: tokens.textSecondary }}
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="space-y-0.5">
              <button
                type="button"
                onClick={() => {
                  handlePlayNext(contextTrack);
                  setContextTrack(null);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <ListPlus className="w-[18px] h-[18px]" style={{ color: tokens.accentHex }} />
                Play Next
              </button>
              <button
                type="button"
                onClick={() => {
                  handleAddToQueue(contextTrack);
                  setContextTrack(null);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <ListMusic className="w-[18px] h-[18px]" style={{ color: tokens.accentHex }} />
                Add to Queue
              </button>
              <button
                type="button"
                onClick={() => {
                  handleToggleFavorite(contextTrack.id);
                  setContextTrack(null);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <Heart
                  className={`w-[18px] h-[18px] ${
                    contextTrack.favorite ? 'fill-[#FA2D48] text-[#FA2D48]' : ''
                  }`}
                  style={
                    contextTrack.favorite ? undefined : { color: tokens.accentHex }
                  }
                />
                {contextTrack.favorite ? 'Undo Favorite' : 'Favorite'}
              </button>
              <button
                type="button"
                onClick={() => {
                  handleStartAutoMix(contextTrack);
                  setContextTrack(null);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <Radio className="w-[18px] h-[18px]" style={{ color: tokens.accentHex }} />
                Create Station
              </button>
              <button
                type="button"
                onClick={() => {
                  const album = contextTrack.album;
                  setContextTrack(null);
                  navigateToAlbum(album);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <Disc className="w-[18px] h-[18px]" style={{ color: tokens.accentHex }} />
                Go to Album
              </button>
              <button
                type="button"
                onClick={() => {
                  const artist = contextTrack.artist;
                  setContextTrack(null);
                  navigateToArtist(artist);
                }}
                className={`w-full flex items-center gap-3 px-3 py-3 rounded-[14px] text-[15.5px] font-medium text-left transition-colors ${tokens.hoverBg}`}
                style={{ color: tokens.textPrimary }}
              >
                <User className="w-[18px] h-[18px]" style={{ color: tokens.accentHex }} />
                Go to Artist
              </button>
            </div>
          </div>
        </div>
      )}

      {/* NEW PLAYLIST MODAL */}
      {isNewPlaylistOpen && (
        <div
          className="fixed inset-0 z-[105] flex items-end sm:items-center justify-center bg-black/55 backdrop-blur-md p-0 sm:p-4 animate-fade-in"
          onClick={() => setIsNewPlaylistOpen(false)}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className={`w-full max-w-[420px] rounded-t-[30px] sm:rounded-[28px] border p-5 space-y-4 max-h-[82vh] flex flex-col ${tokens.glassSheetClass}`}
          >
            <div className="flex items-center justify-between">
              <h2
                className="text-[20px] font-bold tracking-[-0.02em]"
                style={{ color: tokens.textPrimary }}
              >
                New Playlist
              </h2>
              <button
                type="button"
                onClick={() => setIsNewPlaylistOpen(false)}
                className="text-[15px] font-medium"
                style={{ color: tokens.textSecondary }}
              >
                Cancel
              </button>
            </div>

            <input
              type="text"
              value={newPlaylistName}
              onChange={(e) => setNewPlaylistName(e.target.value)}
              placeholder="Playlist Title"
              autoFocus
              className="w-full px-4 h-[46px] rounded-[14px] outline-none text-[16px]"
              style={{
                backgroundColor: tokens.bgCard,
                color: tokens.textPrimary,
                boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
              }}
            />

            <div className="flex-1 min-h-0 overflow-y-auto no-scrollbar space-y-1">
              <p
                className="text-[12.5px] font-semibold px-1 pb-1"
                style={{ color: tokens.textSecondary }}
              >
                Select Songs
              </p>
              {tracks.map((tr) => {
                const selected = newPlaylistTrackIds.includes(tr.id);
                return (
                  <button
                    key={tr.id}
                    type="button"
                    onClick={() =>
                      setNewPlaylistTrackIds((prev) =>
                        selected ? prev.filter((id) => id !== tr.id) : [...prev, tr.id]
                      )
                    }
                    className={`w-full flex items-center gap-3 px-2.5 py-2 rounded-[12px] text-left transition-colors ${tokens.hoverBg}`}
                  >
                    <img
                      src={tr.coverUrl}
                      alt={tr.title}
                      className="w-10 h-10 rounded-[8px] object-cover shrink-0"
                    />
                    <div className="min-w-0 flex-1">
                      <p
                        className="text-[14.5px] font-medium truncate"
                        style={{ color: tokens.textPrimary }}
                      >
                        {tr.title}
                      </p>
                      <p
                        className="text-[12.5px] truncate"
                        style={{ color: tokens.textSecondary }}
                      >
                        {tr.artist}
                      </p>
                    </div>
                    <span
                      className="w-6 h-6 rounded-full flex items-center justify-center text-[12px] font-bold shrink-0"
                      style={{
                        backgroundColor: selected
                          ? tokens.accentHex
                          : 'transparent',
                        color: selected ? '#FFFFFF' : 'transparent',
                        boxShadow: selected
                          ? 'none'
                          : `inset 0 0 0 1.5px ${tokens.separator}`,
                      }}
                    >
                      ✓
                    </span>
                  </button>
                );
              })}
            </div>

            <button
              type="button"
              disabled={!newPlaylistName.trim()}
              onClick={handleCreatePlaylist}
              style={{
                backgroundColor: tokens.accentHex,
                color: '#FFFFFF',
              }}
              className="w-full h-[48px] rounded-full text-[16px] font-semibold transition-transform active:scale-[0.98] disabled:opacity-40"
            >
              Create Playlist
            </button>
          </div>
        </div>
      )}

      {/* SUBTLE LIQUID GLASS TOAST */}
      {toastMessage && (
        <div className="pointer-events-none fixed top-5 inset-x-0 z-[130] flex justify-center px-4 animate-fade-in">
          <div
            className={`px-4 py-2.5 rounded-full text-[13.5px] font-semibold ${tokens.glassPopoverClass}`}
            style={{ color: tokens.textPrimary }}
          >
            {toastMessage}
          </div>
        </div>
      )}
    </div>
  );
}

export default App;
