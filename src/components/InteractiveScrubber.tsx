import React, { useRef, useState } from 'react';

interface InteractiveScrubberProps {
  currentTimeSec: number;
  durationSec: number;
  onSeek: (newTimeSec: number) => void;
  hideTimeLabels?: boolean;
}

export function formatTime(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds < 0) return '0:00';
  const m = Math.floor(seconds / 60);
  const s = Math.floor(seconds % 60);
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}

export const InteractiveScrubber: React.FC<InteractiveScrubberProps> = ({
  currentTimeSec,
  durationSec,
  onSeek,
  hideTimeLabels = false,
}) => {
  const trackRef = useRef<HTMLDivElement>(null);
  const [isDragging, setIsDragging] = useState(false);
  const [dragRatio, setDragRatio] = useState<number | null>(null);

  const safeDuration = Math.max(1, durationSec);
  const liveRatio = Math.max(0, Math.min(1, currentTimeSec / safeDuration));
  const activeRatio = isDragging && dragRatio !== null ? dragRatio : liveRatio;
  const displayedTime = activeRatio * safeDuration;

  const computeRatioFromClientX = (clientX: number): number => {
    const el = trackRef.current;
    if (!el) return 0;
    const rect = el.getBoundingClientRect();
    if (rect.width <= 0) return 0;
    return Math.max(0, Math.min(1, (clientX - rect.left) / rect.width));
  };

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    setIsDragging(true);
    setDragRatio(computeRatioFromClientX(e.clientX));
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!isDragging) return;
    e.stopPropagation();
    setDragRatio(computeRatioFromClientX(e.clientX));
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!isDragging) return;
    e.stopPropagation();
    const ratio = computeRatioFromClientX(e.clientX);
    setIsDragging(false);
    setDragRatio(null);
    onSeek(ratio * safeDuration);
  };

  return (
    <div className="w-full select-none">
      <div
        ref={trackRef}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerCancel={handlePointerUp}
        role="slider"
        aria-label="Seek timeline"
        aria-valuemin={0}
        aria-valuemax={Math.round(safeDuration)}
        aria-valuenow={Math.round(displayedTime)}
        className="relative w-full h-8 flex items-center cursor-pointer touch-none group"
      >
        <div
          className={`w-full rounded-full overflow-hidden relative transition-all duration-200 apple-spring ${
            isDragging
              ? 'h-[12px] bg-white/28'
              : 'h-[7px] group-hover:h-[10px] bg-white/22'
          }`}
          style={{
            boxShadow: 'inset 0 0.5px 1px rgba(0,0,0,0.18)',
          }}
        >
          <div
            className="h-full rounded-full transition-all duration-75"
            style={{
              width: `${activeRatio * 100}%`,
              backgroundColor: isDragging ? '#FFFFFF' : 'rgba(255, 255, 255, 0.84)',
            }}
          />
        </div>
      </div>

      {!hideTimeLabels && (
        <div className="flex items-center justify-between text-[11.5px] font-medium text-white/55 tabular-nums px-0.5 -mt-0.5">
          <span>{formatTime(displayedTime)}</span>
          <span>-{formatTime(Math.max(0, safeDuration - displayedTime))}</span>
        </div>
      )}
    </div>
  );
};

interface AppleVolumePillSliderProps {
  volume: number;
  isMuted: boolean;
  onChange: (val: number) => void;
}

export const AppleVolumePillSlider: React.FC<AppleVolumePillSliderProps> = ({
  volume,
  isMuted,
  onChange,
}) => {
  const ref = useRef<HTMLDivElement>(null);
  const [dragging, setDragging] = useState(false);

  const effective = isMuted ? 0 : Math.max(0, Math.min(1, volume));

  const updateFromX = (clientX: number) => {
    const el = ref.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    if (rect.width <= 0) return;
    onChange(Math.max(0, Math.min(1, (clientX - rect.left) / rect.width)));
  };

  return (
    <div
      ref={ref}
      role="slider"
      aria-label="Volume"
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round(effective * 100)}
      onPointerDown={(e) => {
        e.stopPropagation();
        e.currentTarget.setPointerCapture(e.pointerId);
        setDragging(true);
        updateFromX(e.clientX);
      }}
      onPointerMove={(e) => {
        if (!dragging) return;
        e.stopPropagation();
        updateFromX(e.clientX);
      }}
      onPointerUp={(e) => {
        if (!dragging) return;
        e.stopPropagation();
        setDragging(false);
      }}
      onPointerCancel={() => setDragging(false)}
      className="flex-1 h-8 flex items-center cursor-pointer touch-none group"
    >
      <div
        className={`w-full rounded-full overflow-hidden transition-all duration-200 apple-spring ${
          dragging
            ? 'h-[12px] bg-white/28'
            : 'h-[7px] group-hover:h-[10px] bg-white/20'
        }`}
      >
        <div
          className="h-full rounded-full transition-all duration-75"
          style={{
            width: `${effective * 100}%`,
            backgroundColor: dragging ? '#FFFFFF' : 'rgba(255, 255, 255, 0.82)',
          }}
        />
      </div>
    </div>
  );
};
