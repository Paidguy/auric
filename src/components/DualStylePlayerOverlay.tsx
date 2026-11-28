import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  ArrowDown,
  ArrowUp,
  ChevronDown,
  Clock,
  Disc,
  Heart,
  Infinity as InfinityIcon,
  Languages,
  ListMusic,
  MessageSquareQuote,
  MoreHorizontal,
  Pause,
  Play,
  Radio,
  Repeat,
  Repeat1,
  Shuffle,
  SkipBack,
  SkipForward,
  Sliders,
  Trash2,
  User,
  Volume1,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { AuricSettings, AuricTrack, LyricLine, RepeatMode } from '../types/auric';
import { EQ_PRESETS } from '../data/referenceLibrary';
import { fetchAutomaticLyrics } from '../services/onlineServices';
import {
  AppleVolumePillSlider,
  InteractiveScrubber,
} from './InteractiveScrubber';
import { LivingArtwork } from './LivingArtwork';

interface DualStylePlayerOverlayProps {
  isOpen: boolean;
  onClose: () => void;
  track: AuricTrack;
  isPlaying: boolean;
  currentTimeSec: number;
  volume: number;
  isMuted: boolean;
  shuffle: boolean;
  repeatMode: RepeatMode;
  settings: AuricSettings;
  queueTracks: AuricTrack[];
  historyTracks: AuricTrack[];
  currentQueueIndex: number;
  sleepRemainingSec: number | null;
  onTogglePlay: () => void;
  onPrev: () => void;
  onNext: () => void;
  onSeek: (sec: number) => void;
  onVolumeChange: (val: number) => void;
  onToggleMute: () => void;
  onToggleFavorite: (trackId: string) => void;
  onToggleShuffle: () => void;
  onCycleRepeat: () => void;
  onToggleAutoPlay: () => void;
  onSelectQueueIndex: (idx: number) => void;
  onMoveQueueItem: (fromIdx: number, toIdx: number) => void;
  onRemoveQueueItem: (idx: number) => void;
  onClearUpNext: () => void;
  onPlayTrackDirect: (track: AuricTrack) => void;
  onStartAutoMix: (track: AuricTrack) => void;
  onOpenEqualizer: () => void;
  onSetSleepTimer: (minutes: number | null) => void;
  onUpdateSettings: (patch: Partial<AuricSettings>) => void;
  onGoToAlbum: (albumName: string) => void;
  onGoToArtist: (artistName: string) => void;
  onAttachAutomaticLyrics: (trackId: string, lines: LyricLine[]) => void;
}

type ActiveStageTab = 'artwork' | 'lyrics' | 'queue';

export const DualStylePlayerOverlay: React.FC<DualStylePlayerOverlayProps> = ({
  isOpen,
  onClose,
  track,
  isPlaying,
  currentTimeSec,
  volume,
  isMuted,
  shuffle,
  repeatMode,
  settings,
  queueTracks,
  historyTracks,
  currentQueueIndex,
  sleepRemainingSec,
  onTogglePlay,
  onPrev,
  onNext,
  onSeek,
  onVolumeChange,
  onToggleMute,
  onToggleFavorite,
  onToggleShuffle,
  onCycleRepeat,
  onToggleAutoPlay,
  onSelectQueueIndex,
  onMoveQueueItem,
  onRemoveQueueItem,
  onClearUpNext,
  onPlayTrackDirect,
  onStartAutoMix,
  onOpenEqualizer,
  onSetSleepTimer,
  onUpdateSettings,
  onGoToAlbum,
  onGoToArtist,
  onAttachAutomaticLyrics,
}) => {
  const [stageTab, setStageTab] = useState<ActiveStageTab>('artwork');
  const [queueSubTab, setQueueSubTab] = useState<'upNext' | 'history'>('upNext');
  const [showMoreMenu, setShowMoreMenu] = useState(false);
  const [showQualityInfo, setShowQualityInfo] = useState(false);
  const [isLoadingLyrics, setIsLoadingLyrics] = useState(false);

  const activeLyricRef = useRef<HTMLButtonElement | null>(null);
  const dragStartYRef = useRef<number | null>(null);
  const [dragTranslateY, setDragTranslateY] = useState(0);

  const activeLyricIndex = useMemo(() => {
    if (!track.lyrics.length) return -1;
    let idx = 0;
    for (let i = 0; i < track.lyrics.length; i++) {
      if (currentTimeSec >= track.lyrics[i].timeSec - 0.15) idx = i;
    }
    return idx;
  }, [track.lyrics, currentTimeSec]);

  useEffect(() => {
    if (stageTab === 'lyrics' && activeLyricRef.current) {
      activeLyricRef.current.scrollIntoView({
        behavior: 'smooth',
        block: 'center',
      });
    }
  }, [activeLyricIndex, stageTab]);

  // Quietly look up synced lyrics automatically if the track has none
  useEffect(() => {
    if (!isOpen || stageTab !== 'lyrics' || track.lyrics.length > 0) return;
    let cancelled = false;
    setIsLoadingLyrics(true);
    fetchAutomaticLyrics(track.title, track.artist).then((lines) => {
      if (cancelled) return;
      setIsLoadingLyrics(false);
      if (lines && lines.length > 0) {
        onAttachAutomaticLyrics(track.id, lines);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [isOpen, stageTab, track.id, track.title, track.artist, track.lyrics.length, onAttachAutomaticLyrics]);

  useEffect(() => {
    if (!isOpen) {
      setShowMoreMenu(false);
      setShowQualityInfo(false);
    }
  }, [isOpen]);

  if (!isOpen) return null;

  const isHiRes =
    settings.audioQuality === 'hiResLossless' && track.sampleRateHz >= 88200;
  const qualityLabel =
    settings.audioQuality === 'highEfficiency'
      ? null
      : isHiRes
      ? 'Hi-Res Lossless'
      : 'Lossless';

  const hasTranslations = track.lyrics.some((l) => Boolean(l.translatedText));
  const upNextTracks = queueTracks.slice(currentQueueIndex + 1);

  return (
    <div
      style={{
        transform: `translateY(${dragTranslateY}px)`,
        transition:
          dragTranslateY > 0
            ? 'none'
            : 'transform 340ms cubic-bezier(0.22, 1, 0.36, 1)',
      }}
      className="fixed inset-0 z-[85] flex flex-col overflow-hidden text-white select-none animate-now-playing bg-[#0C0C0E]"
      onClick={() => {
        if (showMoreMenu) setShowMoreMenu(false);
        if (showQualityInfo) setShowQualityInfo(false);
      }}
    >
      {/* Natural Artwork-Aware Blurred Backdrop */}
      <div className="pointer-events-none absolute inset-0 overflow-hidden">
        <img
          src={track.coverUrl}
          alt=""
          className="absolute inset-0 w-full h-full object-cover scale-[1.85] blur-[95px] opacity-65 saturate-150 transition-all duration-1000"
        />
        <div
          className="absolute inset-0 transition-colors duration-700"
          style={{
            background: `radial-gradient(circle at 22% 16%, ${track.dominantColor}50 0%, transparent 56%), radial-gradient(circle at 82% 84%, ${
              track.secondaryColor || track.dominantColor
            }66 0%, rgba(10,10,12,0.78) 72%)`,
          }}
        />
        <div className="absolute inset-0 bg-gradient-to-b from-black/22 via-black/32 to-black/68" />
      </div>

      {/* Pull-Down Dismiss Grabber */}
      <div
        onPointerDown={(e) => {
          dragStartYRef.current = e.clientY;
        }}
        onPointerMove={(e) => {
          if (dragStartYRef.current === null) return;
          const dy = e.clientY - dragStartYRef.current;
          if (dy > 0) setDragTranslateY(Math.min(260, dy * 0.72));
        }}
        onPointerUp={() => {
          if (dragTranslateY > 82) {
            setDragTranslateY(0);
            dragStartYRef.current = null;
            onClose();
            return;
          }
          setDragTranslateY(0);
          dragStartYRef.current = null;
        }}
        className="relative z-20 flex flex-col items-center pt-3.5 pb-2 cursor-grab active:cursor-grabbing shrink-0"
      >
        <button
          type="button"
          onClick={onClose}
          aria-label="Minimize Now Playing"
          className="group py-2 px-10 flex items-center justify-center"
        >
          <span className="w-10 h-[5px] rounded-full bg-white/35 group-hover:bg-white/60 transition-colors" />
        </button>
      </div>

      {/* Main Centered Stage */}
      <div className="relative z-10 flex-1 w-full max-w-[440px] mx-auto px-7 sm:px-8 flex flex-col justify-between min-h-0 pb-6 sm:pb-8">
        {/* Compact Header for Lyrics & Queue */}
        {stageTab !== 'artwork' && (
          <div className="flex items-center justify-between gap-3 pt-1 pb-3 shrink-0">
            <button
              type="button"
              onClick={() => setStageTab('artwork')}
              className="flex items-center gap-3 min-w-0 text-left group"
            >
              <img
                src={track.coverUrl}
                alt={track.title}
                className="w-12 h-12 rounded-[10px] object-cover shadow-md apple-artwork-border shrink-0"
              />
              <div className="min-w-0">
                <p className="text-[16px] font-bold text-white truncate tracking-[-0.015em]">
                  {track.title}
                </p>
                <p className="text-[14px] text-white/65 truncate">
                  {track.artist}
                </p>
              </div>
            </button>

            <div className="flex items-center gap-2 shrink-0">
              {stageTab === 'lyrics' && hasTranslations && (
                <button
                  type="button"
                  onClick={() =>
                    onUpdateSettings({
                      showLyricsTranslation: !settings.showLyricsTranslation,
                    })
                  }
                  aria-label="Toggle Lyrics Translations"
                  className={`w-9 h-9 rounded-full flex items-center justify-center transition-all ${
                    settings.showLyricsTranslation
                      ? 'bg-white text-black'
                      : 'bg-white/14 text-white/80 hover:bg-white/22'
                  }`}
                >
                  <Languages className="w-4 h-4" />
                </button>
              )}
              <button
                type="button"
                onClick={() => onToggleFavorite(track.id)}
                aria-label="Favorite"
                className="w-9 h-9 rounded-full bg-white/14 hover:bg-white/22 flex items-center justify-center transition-transform active:scale-90"
              >
                <Heart
                  className={`w-[17px] h-[17px] ${
                    track.favorite
                      ? 'fill-[#FA2D48] text-[#FA2D48]'
                      : 'text-white/85'
                  }`}
                />
              </button>
            </div>
          </div>
        )}

        {/* STAGE 1: ARTWORK */}
        {stageTab === 'artwork' && (
          <div className="flex-1 flex flex-col justify-evenly min-h-0">
            <div className="w-full max-w-[336px] mx-auto my-auto py-2">
              <LivingArtwork
                track={track}
                isPlaying={isPlaying}
                onSwipeNext={onNext}
                onSwipePrev={onPrev}
                onDoubleTap={() => onToggleFavorite(track.id)}
              />
            </div>

            {/* Track Title, Artist & Favorite / More Controls */}
            <div className="flex items-center justify-between gap-3 pt-2 relative">
              <div className="min-w-0 flex-1">
                <h1 className="text-[22px] sm:text-[24px] font-bold tracking-[-0.022em] text-white truncate leading-tight">
                  {track.title}
                </h1>
                <button
                  type="button"
                  onClick={() => {
                    onClose();
                    onGoToArtist(track.artist);
                  }}
                  className="text-[18px] sm:text-[19px] font-medium text-white/68 hover:text-white truncate block max-w-full text-left mt-0.5 transition-colors"
                >
                  {track.artist}
                </button>
              </div>

              <div className="flex items-center gap-2 shrink-0">
                <button
                  type="button"
                  onClick={() => onToggleFavorite(track.id)}
                  aria-label="Favorite song"
                  className="w-9 h-9 rounded-full bg-white/14 hover:bg-white/22 flex items-center justify-center transition-transform active:scale-90"
                >
                  <Heart
                    className={`w-[18px] h-[18px] ${
                      track.favorite
                        ? 'fill-[#FA2D48] text-[#FA2D48]'
                        : 'text-white/90'
                    }`}
                  />
                </button>

                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    setShowQualityInfo(false);
                    setShowMoreMenu((prev) => !prev);
                  }}
                  aria-label="More options"
                  className="w-9 h-9 rounded-full bg-white/14 hover:bg-white/22 flex items-center justify-center transition-transform active:scale-90"
                >
                  <MoreHorizontal className="w-[18px] h-[18px] text-white/90" />
                </button>
              </div>

              {/* Liquid Glass More Popover */}
              {showMoreMenu && (
                <div
                  onClick={(e) => e.stopPropagation()}
                  className="absolute right-0 bottom-12 z-40 w-[240px] rounded-[22px] liquid-glass-popover-dark p-1.5 text-white animate-popover"
                >
                  <button
                    type="button"
                    onClick={() => {
                      setShowMoreMenu(false);
                      onClose();
                      onGoToAlbum(track.album);
                    }}
                    className="w-full flex items-center gap-3 px-3.5 py-2.5 rounded-[14px] hover:bg-white/10 text-[14.5px] font-medium text-left transition-colors"
                  >
                    <Disc className="w-[17px] h-[17px] text-white/75" />
                    Go to Album
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setShowMoreMenu(false);
                      onClose();
                      onGoToArtist(track.artist);
                    }}
                    className="w-full flex items-center gap-3 px-3.5 py-2.5 rounded-[14px] hover:bg-white/10 text-[14.5px] font-medium text-left transition-colors"
                  >
                    <User className="w-[17px] h-[17px] text-white/75" />
                    Go to Artist
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setShowMoreMenu(false);
                      onStartAutoMix(track);
                    }}
                    className="w-full flex items-center gap-3 px-3.5 py-2.5 rounded-[14px] hover:bg-white/10 text-[14.5px] font-medium text-left transition-colors"
                  >
                    <Radio className="w-[17px] h-[17px] text-white/75" />
                    Create Station
                  </button>
                  <div className="h-[0.5px] bg-white/12 my-1 mx-2" />
                  <button
                    type="button"
                    onClick={() => {
                      setShowMoreMenu(false);
                      onOpenEqualizer();
                    }}
                    className="w-full flex items-center justify-between px-3.5 py-2.5 rounded-[14px] hover:bg-white/10 text-[14.5px] font-medium text-left transition-colors"
                  >
                    <span className="flex items-center gap-3">
                      <Sliders className="w-[17px] h-[17px] text-white/75" />
                      Equalizer
                    </span>
                    <span className="text-[12px] text-white/50">
                      {settings.eqEnabled
                        ? EQ_PRESETS[settings.eqPreset].label
                        : 'Off'}
                    </span>
                  </button>

                  <div className="h-[0.5px] bg-white/12 my-1 mx-2" />
                  <div className="px-3.5 py-2">
                    <div className="flex items-center justify-between text-[12px] text-white/60 mb-2">
                      <span className="flex items-center gap-1.5 font-medium">
                        <Clock className="w-3.5 h-3.5" />
                        Sleep Timer
                      </span>
                      {sleepRemainingSec !== null && (
                        <span className="tabular-nums text-white font-semibold">
                          {Math.ceil(sleepRemainingSec / 60)}m
                        </span>
                      )}
                    </div>
                    <div className="grid grid-cols-4 gap-1">
                      {[null, 15, 30, 60].map((min) => {
                        const active = settings.sleepTimerMinutes === min;
                        return (
                          <button
                            key={String(min)}
                            type="button"
                            onClick={() => onSetSleepTimer(min)}
                            className={`py-1 rounded-lg text-[12px] font-semibold transition-colors ${
                              active
                                ? 'bg-white text-black'
                                : 'bg-white/10 text-white/80 hover:bg-white/18'
                            }`}
                          >
                            {min ? `${min}m` : 'Off'}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                </div>
              )}
            </div>
          </div>
        )}

        {/* STAGE 2: TIME-SYNCED LYRICS */}
        {stageTab === 'lyrics' && (
          <div className="flex-1 min-h-0 overflow-y-auto no-scrollbar py-6 space-y-6">
            {isLoadingLyrics ? (
              <div className="h-full flex items-center justify-center text-white/55 text-[15px] font-medium">
                Loading lyrics…
              </div>
            ) : track.lyrics.length === 0 ? (
              <div className="h-full flex flex-col items-center justify-center text-center px-6 space-y-2">
                <MessageSquareQuote className="w-9 h-9 text-white/30" />
                <p className="text-[17px] font-semibold text-white/75">
                  Lyrics Unavailable
                </p>
                <p className="text-[13.5px] text-white/45">
                  Enjoy the instrumental or jump back to album artwork.
                </p>
              </div>
            ) : (
              track.lyrics.map((line, idx) => {
                const isActive = idx === activeLyricIndex;
                const isPast = idx < activeLyricIndex;
                return (
                  <button
                    key={`${line.timeSec}-${idx}`}
                    ref={isActive ? activeLyricRef : null}
                    type="button"
                    onClick={() => onSeek(line.timeSec)}
                    className={`w-full text-left block transition-all duration-500 apple-spring ${
                      isActive
                        ? 'opacity-100 scale-[1.01] origin-left'
                        : isPast
                        ? 'opacity-35 hover:opacity-70 blur-[0.4px]'
                        : 'opacity-48 hover:opacity-80 blur-[0.5px]'
                    }`}
                  >
                    <p className="text-[26px] sm:text-[28px] font-bold leading-[1.24] tracking-[-0.025em] text-white">
                      {line.text}
                    </p>
                    {settings.showLyricsTranslation && line.romanizedText && (
                      <p className="text-[14.5px] font-medium text-white/60 mt-1.5">
                        {line.romanizedText}
                      </p>
                    )}
                    {settings.showLyricsTranslation && line.translatedText && (
                      <p className="text-[15.5px] font-medium text-white/72 mt-1">
                        {line.translatedText}
                      </p>
                    )}
                  </button>
                );
              })
            )}
          </div>
        )}

        {/* STAGE 3: PLAYING NEXT QUEUE */}
        {stageTab === 'queue' && (
          <div className="flex-1 min-h-0 flex flex-col overflow-hidden">
            {/* Queue Controls Row */}
            <div className="flex items-center justify-between gap-2 pb-3 shrink-0">
              <div className="inline-flex items-center gap-1 p-1 rounded-full bg-white/10">
                <button
                  type="button"
                  onClick={() => setQueueSubTab('upNext')}
                  className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold transition-all ${
                    queueSubTab === 'upNext'
                      ? 'bg-white text-black'
                      : 'text-white/70 hover:text-white'
                  }`}
                >
                  Playing Next
                </button>
                <button
                  type="button"
                  onClick={() => setQueueSubTab('history')}
                  className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold transition-all ${
                    queueSubTab === 'history'
                      ? 'bg-white text-black'
                      : 'text-white/70 hover:text-white'
                  }`}
                >
                  History
                </button>
              </div>

              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  onClick={onToggleShuffle}
                  aria-label="Shuffle"
                  className={`w-9 h-9 rounded-full flex items-center justify-center transition-all ${
                    shuffle
                      ? 'bg-white text-black'
                      : 'bg-white/12 text-white/78 hover:bg-white/20'
                  }`}
                >
                  <Shuffle className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={onCycleRepeat}
                  aria-label="Repeat"
                  className={`w-9 h-9 rounded-full flex items-center justify-center transition-all ${
                    repeatMode !== 'off'
                      ? 'bg-white text-black'
                      : 'bg-white/12 text-white/78 hover:bg-white/20'
                  }`}
                >
                  {repeatMode === 'one' ? (
                    <Repeat1 className="w-4 h-4" />
                  ) : (
                    <Repeat className="w-4 h-4" />
                  )}
                </button>
                <button
                  type="button"
                  onClick={onToggleAutoPlay}
                  aria-label="AutoPlay"
                  className={`w-9 h-9 rounded-full flex items-center justify-center transition-all ${
                    settings.autoPlay
                      ? 'bg-white text-black'
                      : 'bg-white/12 text-white/78 hover:bg-white/20'
                  }`}
                >
                  <InfinityIcon className="w-4 h-4" />
                </button>
              </div>
            </div>

            {queueSubTab === 'upNext' ? (
              <div className="flex-1 min-h-0 overflow-y-auto no-scrollbar space-y-1.5 pb-4">
                <div className="flex items-center justify-between px-1 pb-1">
                  <span className="text-[13px] font-semibold text-white/60">
                    Continue Playing
                  </span>
                  {upNextTracks.length > 0 && (
                    <button
                      type="button"
                      onClick={onClearUpNext}
                      className="text-[13px] font-semibold text-white/75 hover:text-white transition-colors"
                    >
                      Clear
                    </button>
                  )}
                </div>

                {upNextTracks.length === 0 ? (
                  <div className="py-12 text-center space-y-1.5">
                    <p className="text-[15px] font-semibold text-white/70">
                      Queue is empty
                    </p>
                    <p className="text-[13px] text-white/45">
                      {settings.autoPlay
                        ? 'Similar songs will play automatically.'
                        : 'Turn on AutoPlay or add songs from your library.'}
                    </p>
                  </div>
                ) : (
                  upNextTracks.map((qt, relIdx) => {
                    const absIdx = currentQueueIndex + 1 + relIdx;
                    return (
                      <div
                        key={`${qt.id}-${absIdx}`}
                        className="flex items-center gap-3 p-2 rounded-[14px] hover:bg-white/10 transition-colors group"
                      >
                        <button
                          type="button"
                          onClick={() => onSelectQueueIndex(absIdx)}
                          className="flex items-center gap-3 min-w-0 flex-1 text-left"
                        >
                          <img
                            src={qt.coverUrl}
                            alt={qt.title}
                            className="w-11 h-11 rounded-[8px] object-cover apple-artwork-border shrink-0"
                          />
                          <div className="min-w-0 flex-1">
                            <p className="text-[15px] font-semibold text-white truncate">
                              {qt.title}
                            </p>
                            <p className="text-[13px] text-white/60 truncate">
                              {qt.artist}
                            </p>
                          </div>
                        </button>

                        <div className="flex items-center gap-0.5 opacity-80 group-hover:opacity-100">
                          {relIdx > 0 && (
                            <button
                              type="button"
                              onClick={() => onMoveQueueItem(absIdx, absIdx - 1)}
                              aria-label="Move up"
                              className="w-7 h-7 rounded-full hover:bg-white/15 flex items-center justify-center text-white/70 hover:text-white"
                            >
                              <ArrowUp className="w-3.5 h-3.5" />
                            </button>
                          )}
                          {absIdx < queueTracks.length - 1 && (
                            <button
                              type="button"
                              onClick={() => onMoveQueueItem(absIdx, absIdx + 1)}
                              aria-label="Move down"
                              className="w-7 h-7 rounded-full hover:bg-white/15 flex items-center justify-center text-white/70 hover:text-white"
                            >
                              <ArrowDown className="w-3.5 h-3.5" />
                            </button>
                          )}
                          <button
                            type="button"
                            onClick={() => onRemoveQueueItem(absIdx)}
                            aria-label="Remove from queue"
                            className="w-7 h-7 rounded-full hover:bg-white/15 flex items-center justify-center text-white/60 hover:text-[#FF453A]"
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>
                    );
                  })
                )}
              </div>
            ) : (
              <div className="flex-1 min-h-0 overflow-y-auto no-scrollbar space-y-1.5 pb-4">
                {historyTracks.length === 0 ? (
                  <div className="py-12 text-center text-[14px] text-white/50">
                    Songs you play will appear here.
                  </div>
                ) : (
                  historyTracks.map((ht, idx) => (
                    <button
                      key={`${ht.id}-hist-${idx}`}
                      type="button"
                      onClick={() => onPlayTrackDirect(ht)}
                      className="w-full flex items-center gap-3 p-2 rounded-[14px] hover:bg-white/10 transition-colors text-left"
                    >
                      <img
                        src={ht.coverUrl}
                        alt={ht.title}
                        className="w-11 h-11 rounded-[8px] object-cover apple-artwork-border shrink-0"
                      />
                      <div className="min-w-0 flex-1">
                        <p className="text-[15px] font-semibold text-white truncate">
                          {ht.title}
                        </p>
                        <p className="text-[13px] text-white/60 truncate">
                          {ht.artist}
                        </p>
                      </div>
                    </button>
                  ))
                )}
              </div>
            )}
          </div>
        )}

        {/* TRANSPORT, SCRUBBER, VOLUME & BOTTOM UTILITY BAR */}
        <div className="shrink-0 space-y-4 pt-2">
          {/* Scrubber + Subtle Apple Lossless Label */}
          <div className="relative">
            <InteractiveScrubber
              currentTimeSec={currentTimeSec}
              durationSec={track.durationSec}
              onSeek={onSeek}
            />

            {qualityLabel && (
              <div className="flex justify-center -mt-3.5">
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    setShowMoreMenu(false);
                    setShowQualityInfo((prev) => !prev);
                  }}
                  className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-md bg-white/10 hover:bg-white/18 text-[11px] font-semibold text-white/75 tracking-[-0.01em] transition-colors"
                >
                  <span>{qualityLabel}</span>
                </button>
              </div>
            )}

            {/* Quiet Audio Quality Popover */}
            {showQualityInfo && qualityLabel && (
              <div
                onClick={(e) => e.stopPropagation()}
                className="absolute left-1/2 -translate-x-1/2 bottom-9 z-40 w-[236px] rounded-[20px] liquid-glass-popover-dark p-3.5 text-center animate-popover"
              >
                <p className="text-[14px] font-bold text-white">{qualityLabel}</p>
                <p className="text-[12.5px] text-white/65 mt-1">
                  {track.bitDepth}-bit / {(track.sampleRateHz / 1000).toFixed(1).replace(/\.0$/, '')} kHz {track.format}
                </p>
                {settings.soundCheck && (
                  <p className="text-[11.5px] text-white/45 mt-1">
                    Sound Check Active
                  </p>
                )}
              </div>
            )}
          </div>

          {/* Iconic Borderless Apple Music Transport Controls */}
          <div className="flex items-center justify-center gap-11 sm:gap-12 py-1">
            <button
              type="button"
              onClick={onPrev}
              aria-label="Previous song"
              className="w-12 h-12 rounded-full flex items-center justify-center text-white/95 hover:bg-white/10 transition-transform active:scale-85"
            >
              <SkipBack className="w-9 h-9 fill-current" />
            </button>

            <button
              type="button"
              onClick={onTogglePlay}
              aria-label={isPlaying ? 'Pause' : 'Play'}
              className="w-16 h-16 rounded-full flex items-center justify-center text-white hover:bg-white/10 transition-transform active:scale-85"
            >
              {isPlaying ? (
                <Pause className="w-11 h-11 fill-current" />
              ) : (
                <Play className="w-11 h-11 fill-current ml-1" />
              )}
            </button>

            <button
              type="button"
              onClick={onNext}
              aria-label="Next song"
              className="w-12 h-12 rounded-full flex items-center justify-center text-white/95 hover:bg-white/10 transition-transform active:scale-85"
            >
              <SkipForward className="w-9 h-9 fill-current" />
            </button>
          </div>

          {/* Volume Pill Slider */}
          <div className="flex items-center gap-3 px-1">
            <button
              type="button"
              onClick={onToggleMute}
              aria-label={isMuted ? 'Unmute' : 'Mute'}
              className="text-white/55 hover:text-white transition-colors"
            >
              {isMuted || volume === 0 ? (
                <VolumeX className="w-4 h-4" />
              ) : (
                <Volume1 className="w-4 h-4" />
              )}
            </button>
            <AppleVolumePillSlider
              volume={volume}
              isMuted={isMuted}
              onChange={onVolumeChange}
            />
            <Volume2 className="w-4 h-4 text-white/55 shrink-0" />
          </div>

          {/* Authentic 3-Button Bottom Apple Music Bar */}
          <div className="flex items-center justify-around pt-1">
            <button
              type="button"
              onClick={() =>
                setStageTab((prev) => (prev === 'lyrics' ? 'artwork' : 'lyrics'))
              }
              aria-label="Lyrics"
              className={`w-11 h-11 rounded-full flex items-center justify-center transition-all active:scale-90 ${
                stageTab === 'lyrics'
                  ? 'bg-white text-black shadow-sm'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              <MessageSquareQuote className="w-[21px] h-[21px]" />
            </button>

            <button
              type="button"
              onClick={onOpenEqualizer}
              aria-label="Equalizer"
              className={`w-11 h-11 rounded-full flex items-center justify-center transition-all active:scale-90 ${
                settings.eqEnabled
                  ? 'bg-white/22 text-white'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              <Sliders className="w-[20px] h-[20px]" />
            </button>

            <button
              type="button"
              onClick={() =>
                setStageTab((prev) => (prev === 'queue' ? 'artwork' : 'queue'))
              }
              aria-label="Playing Next"
              className={`w-11 h-11 rounded-full flex items-center justify-center transition-all active:scale-90 ${
                stageTab === 'queue'
                  ? 'bg-white text-black shadow-sm'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              <ListMusic className="w-[21px] h-[21px]" />
            </button>
          </div>
        </div>
      </div>

      {/* Desktop Close Affordance */}
      <button
        type="button"
        onClick={onClose}
        aria-label="Close Now Playing"
        className="hidden sm:flex absolute top-5 right-6 z-30 w-10 h-10 rounded-full liquid-glass-control-dark items-center justify-center text-white/85 hover:text-white transition-transform active:scale-90"
      >
        <ChevronDown className="w-5 h-5" />
      </button>
    </div>
  );
};
