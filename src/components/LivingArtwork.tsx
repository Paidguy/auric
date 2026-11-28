import React, { useRef, useState } from 'react';
import { AuricTrack } from '../types/auric';

interface LivingArtworkProps {
  track: AuricTrack;
  isPlaying: boolean;
  onSwipeNext?: () => void;
  onSwipePrev?: () => void;
  onDoubleTap?: () => void;
}

export const LivingArtwork: React.FC<LivingArtworkProps> = ({
  track,
  isPlaying,
  onSwipeNext,
  onSwipePrev,
  onDoubleTap,
}) => {
  const [dragOffsetX, setDragOffsetX] = useState(0);
  const [gestureFeedback, setGestureFeedback] = useState<string | null>(null);
  const pointerStartRef = useRef<{ x: number; y: number } | null>(null);
  const lastTapRef = useRef<number>(0);

  const showFeedback = (label: string) => {
    setGestureFeedback(label);
    window.setTimeout(() => {
      setGestureFeedback((prev) => (prev === label ? null : prev));
    }, 600);
  };

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    pointerStartRef.current = { x: e.clientX, y: e.clientY };
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerStartRef.current) return;
    const dx = e.clientX - pointerStartRef.current.x;
    if (Math.abs(dx) > 10) {
      setDragOffsetX(Math.max(-80, Math.min(80, dx * 0.42)));
    }
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    setDragOffsetX(0);
    const start = pointerStartRef.current;
    pointerStartRef.current = null;
    if (!start) return;

    const dx = e.clientX - start.x;
    const dy = e.clientY - start.y;

    if (Math.abs(dx) > 54 && Math.abs(dx) > Math.abs(dy) * 1.3) {
      if (dx < 0 && onSwipeNext) {
        showFeedback('Next');
        onSwipeNext();
      } else if (dx > 0 && onSwipePrev) {
        showFeedback('Previous');
        onSwipePrev();
      }
      return;
    }

    if (Math.abs(dx) < 14 && Math.abs(dy) < 14) {
      const now = Date.now();
      if (now - lastTapRef.current < 320) {
        lastTapRef.current = 0;
        if (onDoubleTap) {
          showFeedback(track.favorite ? 'Removed Favorite' : 'Favorited');
          onDoubleTap();
        }
      } else {
        lastTapRef.current = now;
      }
    }
  };

  return (
    <div
      onPointerDown={handlePointerDown}
      onPointerMove={handlePointerMove}
      onPointerUp={handlePointerUp}
      onPointerLeave={() => setDragOffsetX(0)}
      style={{
        transform: `translateX(${dragOffsetX}px) scale(${isPlaying ? 1 : 0.87})`,
        transition:
          dragOffsetX !== 0
            ? 'none'
            : 'transform 420ms cubic-bezier(0.22, 1, 0.36, 1)',
      }}
      className="relative w-full aspect-square select-none touch-pan-y mx-auto flex items-center justify-center"
    >
      {/* Subtle natural color spill beneath artwork */}
      <div
        className="absolute -inset-4 rounded-[24px] blur-3xl transition-opacity duration-700 pointer-events-none"
        style={{
          opacity: isPlaying ? 0.34 : 0.14,
          background: `radial-gradient(circle at 50% 58%, ${track.dominantColor}, ${
            track.secondaryColor || '#1C1C1E'
          }, transparent 72%)`,
        }}
      />

      {/* Album Cover Frame */}
      <div
        className={`relative w-full h-full rounded-[16px] overflow-hidden apple-artwork-border transition-shadow duration-500 ${
          isPlaying
            ? 'shadow-[0_28px_64px_rgba(0,0,0,0.56),0_8px_22px_rgba(0,0,0,0.30)]'
            : 'shadow-[0_12px_28px_rgba(0,0,0,0.32)]'
        }`}
      >
        <img
          src={track.coverUrl}
          alt={track.title}
          draggable={false}
          className="w-full h-full object-cover"
        />

        {gestureFeedback && (
          <div className="absolute inset-0 flex items-center justify-center bg-black/25 pointer-events-none animate-fade-in">
            <span className="px-4 py-1.5 rounded-full liquid-glass-control-dark text-white text-[13px] font-semibold tracking-tight">
              {gestureFeedback}
            </span>
          </div>
        )}
      </div>
    </div>
  );
};
