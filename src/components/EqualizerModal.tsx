import React from 'react';
import { RotateCcw, X } from 'lucide-react';
import { AuricSettings, EqPresetId } from '../types/auric';
import { EQ_FREQUENCIES, EQ_PRESETS } from '../data/referenceLibrary';
import { MornyeSwitch, MornyeThemeTokens } from './MornyeDesignSystem';

interface EqualizerModalProps {
  isOpen: boolean;
  onClose: () => void;
  settings: AuricSettings;
  onUpdateSettings: (patch: Partial<AuricSettings>) => void;
  tokens: MornyeThemeTokens;
}

export const EqualizerModal: React.FC<EqualizerModalProps> = ({
  isOpen,
  onClose,
  settings,
  onUpdateSettings,
  tokens,
}) => {
  if (!isOpen) return null;

  const activeGains = settings.eqEnabled
    ? settings.eqBands
    : [0, 0, 0, 0, 0, 0];

  const handlePresetSelect = (presetId: EqPresetId) => {
    onUpdateSettings({
      eqEnabled: true,
      eqPreset: presetId,
      eqBands: [...EQ_PRESETS[presetId].gains],
    });
  };

  const handleBandChange = (idx: number, val: number) => {
    const next = [...settings.eqBands];
    next[idx] = val;
    onUpdateSettings({
      eqEnabled: true,
      eqPreset: 'custom',
      eqBands: next,
    });
  };

  const handleReset = () => {
    onUpdateSettings({
      eqPreset: 'flat',
      eqBands: [0, 0, 0, 0, 0, 0],
    });
  };

  const points = activeGains.map((g, i) => ({
    x: 24 + i * 74,
    y: 66 - (g / 12) * 44,
  }));

  let curvePath = `M ${points[0].x} ${points[0].y}`;
  for (let i = 0; i < points.length - 1; i++) {
    const midX = (points[i].x + points[i + 1].x) / 2;
    curvePath += ` Q ${points[i].x} ${points[i].y}, ${midX} ${
      (points[i].y + points[i + 1].y) / 2
    }`;
  }
  const lastPt = points[points.length - 1];
  curvePath += ` T ${lastPt.x} ${lastPt.y}`;
  const areaPath = `${curvePath} L ${lastPt.x} 118 L ${points[0].x} 118 Z`;

  return (
    <div
      className="fixed inset-0 z-[105] flex items-end sm:items-center justify-center bg-black/55 backdrop-blur-md p-0 sm:p-4 animate-fade-in"
      onClick={onClose}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        className={`w-full max-w-[460px] rounded-t-[32px] sm:rounded-[30px] border overflow-hidden flex flex-col max-h-[88vh] ${tokens.glassSheetClass}`}
      >
        {/* Drag Handle (Mobile) */}
        <div className="sm:hidden flex justify-center pt-2.5 pb-1">
          <div
            className="w-9 h-[4px] rounded-full"
            style={{ backgroundColor: tokens.separator }}
          />
        </div>

        {/* Header */}
        <div
          className="flex items-center justify-between px-5 pt-4 pb-3.5 border-b"
          style={{ borderColor: tokens.separator }}
        >
          <div>
            <h2
              className="text-[20px] font-bold tracking-[-0.02em]"
              style={{ color: tokens.textPrimary }}
            >
              Equalizer
            </h2>
            <p className="text-[12.5px]" style={{ color: tokens.textSecondary }}>
              {settings.eqEnabled
                ? EQ_PRESETS[settings.eqPreset].label
                : 'Off'}
            </p>
          </div>
          <div className="flex items-center gap-3">
            <MornyeSwitch
              checked={settings.eqEnabled}
              onChange={(checked) => onUpdateSettings({ eqEnabled: checked })}
              accentHex={tokens.accentHex}
              label="Toggle Equalizer"
            />
            <button
              type="button"
              onClick={onClose}
              aria-label="Close Equalizer"
              className={`w-[34px] h-[34px] rounded-full flex items-center justify-center transition-transform active:scale-90 ${tokens.glassControlClass}`}
              style={{ color: tokens.textPrimary }}
            >
              <X className="w-[17px] h-[17px]" />
            </button>
          </div>
        </div>

        <div className="p-5 space-y-5 overflow-y-auto no-scrollbar">
          {/* Presets */}
          <div className="flex flex-wrap gap-2">
            {(Object.keys(EQ_PRESETS) as EqPresetId[])
              .filter((k) => k !== 'custom')
              .map((key) => {
                const active = settings.eqEnabled && settings.eqPreset === key;
                return (
                  <button
                    key={key}
                    type="button"
                    onClick={() => handlePresetSelect(key)}
                    style={{
                      backgroundColor: active
                        ? tokens.accentHex
                        : tokens.bgCard,
                      color: active ? tokens.onAccentHex : tokens.textPrimary,
                      boxShadow: active
                        ? 'none'
                        : `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
                    }}
                    className="px-3.5 py-2 rounded-full text-[13px] font-semibold transition-all active:scale-[0.96]"
                  >
                    {EQ_PRESETS[key].label}
                  </button>
                );
              })}
          </div>

          {/* Smooth Frequency Curve */}
          <div
            className="rounded-[20px] p-4"
            style={{
              backgroundColor: tokens.bgCard,
              boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
              opacity: settings.eqEnabled ? 1 : 0.48,
            }}
          >
            <svg viewBox="0 0 420 128" className="w-full h-[116px] overflow-visible">
              <defs>
                <linearGradient id="auricEqFill" x1="0" y1="0" x2="0" y2="1">
                  <stop
                    offset="0%"
                    stopColor={tokens.accentHex}
                    stopOpacity="0.26"
                  />
                  <stop
                    offset="100%"
                    stopColor={tokens.accentHex}
                    stopOpacity="0.0"
                  />
                </linearGradient>
              </defs>
              <line
                x1="12"
                y1="66"
                x2="408"
                y2="66"
                stroke={tokens.separator}
                strokeDasharray="3 4"
                strokeWidth="1"
              />
              <path d={areaPath} fill="url(#auricEqFill)" />
              <path
                d={curvePath}
                fill="none"
                stroke={tokens.accentHex}
                strokeWidth="2.5"
                strokeLinecap="round"
              />
              {points.map((pt, idx) => (
                <circle
                  key={idx}
                  cx={pt.x}
                  cy={pt.y}
                  r="4.5"
                  fill={tokens.accentHex}
                  stroke={tokens.isLight ? '#FFFFFF' : '#1C1C1E'}
                  strokeWidth="2"
                />
              ))}
            </svg>
          </div>

          {/* 6-Band Sliders */}
          <div
            className="rounded-[20px] p-4 space-y-3"
            style={{
              backgroundColor: tokens.bgCard,
              boxShadow: `inset 0 0 0 0.5px ${tokens.borderSubtle}`,
              opacity: settings.eqEnabled ? 1 : 0.52,
            }}
          >
            {EQ_FREQUENCIES.map((freq, idx) => {
              const val = settings.eqBands[idx] || 0;
              return (
                <div key={freq.hz} className="flex items-center gap-3">
                  <span
                    className="w-12 text-[12.5px] font-medium tabular-nums shrink-0"
                    style={{ color: tokens.textSecondary }}
                  >
                    {freq.label}
                  </span>
                  <input
                    type="range"
                    min={-12}
                    max={12}
                    step={0.5}
                    value={val}
                    aria-label={`${freq.label} equalizer band`}
                    onChange={(e) =>
                      handleBandChange(idx, parseFloat(e.target.value))
                    }
                    className="ios-range flex-1"
                    style={{
                      background: `linear-gradient(to right, ${tokens.accentHex} 0%, ${tokens.accentHex} ${
                        ((val + 12) / 24) * 100
                      }%, ${tokens.separator} ${((val + 12) / 24) * 100}%, ${tokens.separator} 100%)`,
                      height: '4px',
                      borderRadius: '999px',
                    }}
                  />
                  <span
                    className="w-11 text-right text-[12px] font-medium tabular-nums shrink-0"
                    style={{ color: tokens.textSecondary }}
                  >
                    {val > 0 ? `+${val.toFixed(1)}` : val.toFixed(1)}
                  </span>
                </div>
              );
            })}

            <div className="pt-2 flex justify-end">
              <button
                type="button"
                onClick={handleReset}
                className="inline-flex items-center gap-1.5 text-[13px] font-semibold px-3 py-1.5 rounded-full transition-colors"
                style={{ color: tokens.accentHex }}
              >
                <RotateCcw className="w-3.5 h-3.5" />
                Reset to Flat
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
