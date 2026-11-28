import React from 'react';
import { ChevronRight, ChevronLeft } from 'lucide-react';
import { ThemeMode } from '../types/auric';

export interface MornyeThemeTokens {
  bgPrimary: string;
  bgElevated: string;
  bgCard: string;
  bgCardHover: string;
  bgCardInteractive: string;
  textPrimary: string;
  textSecondary: string;
  textMuted: string;
  borderSubtle: string;
  separator: string;
  accentHex: string;
  accentContainerHex: string;
  onAccentContainerHex: string;
  onAccentHex: string;
  glassNavClass: string;
  glassMiniClass: string;
  glassControlClass: string;
  glassLensClass: string;
  glassPopoverClass: string;
  glassSheetClass: string;
  hoverBg: string;
  activeBg: string;
  isLight: boolean;
}

export function getContrastTextForHex(hex: string): string {
  const clean = hex.replace('#', '');
  if (clean.length !== 6) return '#FFFFFF';
  const r = parseInt(clean.slice(0, 2), 16);
  const g = parseInt(clean.slice(2, 4), 16);
  const b = parseInt(clean.slice(4, 6), 16);
  const luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
  return luminance > 0.68 ? '#000000' : '#FFFFFF';
}

export function getThemeTokens(
  themeMode: ThemeMode,
  accentHex = '#FA2D48'
): MornyeThemeTokens {
  const onAccentHex = getContrastTextForHex(accentHex);

  if (themeMode === 'appleLight') {
    return {
      bgPrimary: '#F2F2F7',
      bgElevated: '#FFFFFF',
      bgCard: '#FFFFFF',
      bgCardHover: '#F5F5F8',
      bgCardInteractive: '#E5E5EA',
      textPrimary: '#000000',
      textSecondary: '#6C6C70',
      textMuted: '#8E8E93',
      borderSubtle: 'rgba(60, 60, 67, 0.09)',
      separator: 'rgba(60, 60, 67, 0.15)',
      accentHex,
      accentContainerHex: `${accentHex}16`,
      onAccentContainerHex: accentHex,
      onAccentHex,
      glassNavClass: 'liquid-glass-nav-light',
      glassMiniClass: 'liquid-glass-mini-light',
      glassControlClass: 'liquid-glass-control-light',
      glassLensClass: 'liquid-glass-lens-light',
      glassPopoverClass: 'liquid-glass-popover-light',
      glassSheetClass: 'liquid-glass-sheet-light',
      hoverBg: 'hover:bg-black/[0.035]',
      activeBg: 'active:bg-black/[0.065]',
      isLight: true,
    };
  }

  return {
    bgPrimary: '#000000',
    bgElevated: '#161618',
    bgCard: '#1C1C1E',
    bgCardHover: '#242426',
    bgCardInteractive: '#2C2C2E',
    textPrimary: '#FFFFFF',
    textSecondary: '#8E8E93',
    textMuted: '#636366',
    borderSubtle: 'rgba(255, 255, 255, 0.08)',
    separator: 'rgba(84, 84, 88, 0.42)',
    accentHex,
    accentContainerHex: `${accentHex}24`,
    onAccentContainerHex: accentHex,
    onAccentHex,
    glassNavClass: 'liquid-glass-nav-dark',
    glassMiniClass: 'liquid-glass-mini-dark',
    glassControlClass: 'liquid-glass-control-dark',
    glassLensClass: 'liquid-glass-lens-dark',
    glassPopoverClass: 'liquid-glass-popover-dark',
    glassSheetClass: 'liquid-glass-sheet-dark',
    hoverBg: 'hover:bg-white/[0.045]',
    activeBg: 'active:bg-white/[0.085]',
    isLight: false,
  };
}

interface MornyeSwitchProps {
  checked: boolean;
  onChange: (next: boolean) => void;
  accentHex: string;
  disabled?: boolean;
  label?: string;
}

export const MornyeSwitch: React.FC<MornyeSwitchProps> = ({
  checked,
  onChange,
  accentHex,
  disabled = false,
  label,
}) => (
  <button
    type="button"
    role="switch"
    aria-checked={checked}
    aria-label={label}
    disabled={disabled}
    onClick={(e) => {
      e.stopPropagation();
      if (!disabled) onChange(!checked);
    }}
    style={{
      backgroundColor: checked ? accentHex : 'rgba(120, 120, 128, 0.30)',
      boxShadow: checked
        ? 'inset 0 0.5px 1px rgba(0,0,0,0.14)'
        : 'inset 0 0.5px 2px rgba(0,0,0,0.18)',
    }}
    className={`relative inline-flex h-[31px] w-[54px] shrink-0 items-center rounded-full p-[2px] transition-colors duration-200 ease-out focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-1 ${
      disabled ? 'opacity-40 cursor-not-allowed' : 'cursor-pointer'
    }`}
  >
    <span
      className={`inline-block h-[27px] w-[31px] rounded-full bg-white shadow-[0_3px_8px_rgba(0,0,0,0.22),0_1px_1px_rgba(0,0,0,0.10)] transition-transform duration-200 apple-spring ${
        checked ? 'translate-x-[19px]' : 'translate-x-0'
      }`}
    />
  </button>
);

interface MornyeCardGroupProps {
  children: React.ReactNode;
  className?: string;
  tokens?: MornyeThemeTokens;
  insetDivider?: boolean;
}

export const MornyeCardGroup: React.FC<MornyeCardGroupProps> = ({
  children,
  className = '',
  tokens,
  insetDivider = false,
}) => {
  const validChildren = React.Children.toArray(children).filter(Boolean);
  return (
    <div
      className={`overflow-hidden rounded-[20px] ${className}`}
      style={{
        backgroundColor: tokens?.bgCard ?? '#1C1C1E',
        boxShadow: tokens?.isLight
          ? '0 1px 2px rgba(0, 0, 0, 0.03), inset 0 0 0 0.5px rgba(0, 0, 0, 0.05)'
          : 'inset 0 0 0 0.5px rgba(255, 255, 255, 0.07)',
      }}
    >
      {validChildren.map((child, idx) => {
        if (!React.isValidElement(child)) return child;
        const isLast = idx === validChildren.length - 1;
        return (
          <div key={child.key ?? idx} className="relative">
            {child}
            {!isLast && (
              <div
                className={`h-[0.5px] ${insetDivider ? 'ml-[58px]' : 'ml-4'}`}
                style={{
                  backgroundColor: tokens?.separator ?? 'rgba(84, 84, 88, 0.36)',
                }}
              />
            )}
          </div>
        );
      })}
    </div>
  );
};

interface MornyeRowProps {
  icon?: React.ReactNode;
  iconBgHex?: string;
  title: string;
  subtitle?: string;
  rightText?: string;
  rightElement?: React.ReactNode;
  showChevron?: boolean;
  onClick?: () => void;
  tokens: MornyeThemeTokens;
  danger?: boolean;
  bottomContent?: React.ReactNode;
}

export const MornyeRow: React.FC<MornyeRowProps> = ({
  icon,
  iconBgHex,
  title,
  subtitle,
  rightText,
  rightElement,
  showChevron = false,
  onClick,
  tokens,
  danger = false,
  bottomContent,
}) => {
  const Component = onClick ? 'button' : 'div';

  return (
    <Component
      type={onClick ? 'button' : undefined}
      onClick={onClick}
      className={`w-full text-left px-4 py-3.5 min-h-[48px] transition-colors duration-150 ${
        onClick ? `cursor-pointer ${tokens.hoverBg} ${tokens.activeBg}` : ''
      }`}
    >
      <div className="flex items-center justify-between gap-3">
        <div className="flex items-center gap-3.5 min-w-0 flex-1">
          {icon && (
            <div
              className="w-[30px] h-[30px] rounded-[8px] flex items-center justify-center shrink-0"
              style={{
                backgroundColor: iconBgHex || `${tokens.accentHex}1A`,
                color: iconBgHex ? '#FFFFFF' : danger ? '#FF453A' : tokens.accentHex,
              }}
            >
              {icon}
            </div>
          )}
          <div className="min-w-0 flex-1">
            <div
              className="text-[16px] font-normal leading-snug truncate tracking-[-0.01em]"
              style={{ color: danger ? '#FF453A' : tokens.textPrimary }}
            >
              {title}
            </div>
            {subtitle && (
              <div
                className="text-[12.5px] leading-snug mt-0.5 line-clamp-2"
                style={{ color: tokens.textSecondary }}
              >
                {subtitle}
              </div>
            )}
          </div>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          {rightText && (
            <span
              className="text-[15px] font-normal tabular-nums"
              style={{ color: tokens.textSecondary }}
            >
              {rightText}
            </span>
          )}
          {rightElement}
          {showChevron && (
            <ChevronRight
              className="w-[17px] h-[17px] opacity-45 shrink-0"
              style={{ color: tokens.textSecondary }}
            />
          )}
        </div>
      </div>

      {bottomContent && <div className="mt-3">{bottomContent}</div>}
    </Component>
  );
};

export const MornyeSectionHeader: React.FC<{
  label: string;
  rightAction?: React.ReactNode;
  tokens: MornyeThemeTokens;
}> = ({ label, rightAction, tokens }) => (
  <div className="flex items-center justify-between px-4 pt-6 pb-2">
    <span
      className="text-[13px] font-medium tracking-[-0.005em]"
      style={{ color: tokens.textSecondary }}
    >
      {label}
    </span>
    {rightAction}
  </div>
);

export const MornyePageHeader: React.FC<{
  title: string;
  subtitle?: string;
  backLabel?: string;
  onBack?: () => void;
  rightSlot?: React.ReactNode;
  tokens: MornyeThemeTokens;
}> = ({ title, subtitle, backLabel = 'Back', onBack, rightSlot, tokens }) => (
  <div className="pt-2 pb-4">
    {(onBack || rightSlot) && (
      <div className="flex items-center justify-between gap-3 mb-3 min-h-[40px]">
        {onBack ? (
          <button
            type="button"
            onClick={onBack}
            aria-label={`Back to ${backLabel}`}
            className={`inline-flex items-center gap-1 pl-2.5 pr-3.5 h-[38px] rounded-full text-[15px] font-medium transition-transform duration-150 active:scale-[0.95] ${tokens.glassControlClass}`}
            style={{ color: tokens.textPrimary }}
          >
            <ChevronLeft
              className="w-[18px] h-[18px] -ml-0.5"
              style={{ color: tokens.accentHex }}
            />
            <span>{backLabel}</span>
          </button>
        ) : (
          <div />
        )}
        {rightSlot && <div className="flex items-center gap-2">{rightSlot}</div>}
      </div>
    )}

    <h1
      className="text-[32px] sm:text-[34px] font-bold tracking-[-0.028em] leading-[1.1] px-1"
      style={{ color: tokens.textPrimary }}
    >
      {title}
    </h1>
    {subtitle && (
      <p
        className="text-[14px] leading-relaxed mt-1.5 px-1 max-w-2xl"
        style={{ color: tokens.textSecondary }}
      >
        {subtitle}
      </p>
    )}
  </div>
);

export function MornyePillSelector<T extends string>({
  options,
  value,
  onChange,
  tokens,
  fullWidth = false,
}: {
  options: { id: T; label: string; icon?: React.ReactNode }[];
  value: T;
  onChange: (next: T) => void;
  tokens: MornyeThemeTokens;
  fullWidth?: boolean;
}) {
  return (
    <div
      className={`${
        fullWidth ? 'flex w-full' : 'inline-flex flex-wrap'
      } items-center gap-0.5 p-[3px] rounded-full`}
      style={{
        backgroundColor: tokens.isLight
          ? 'rgba(118, 118, 128, 0.12)'
          : 'rgba(118, 118, 128, 0.24)',
        boxShadow: 'inset 0 0.5px 1px rgba(0,0,0,0.08)',
      }}
    >
      {options.map((opt) => {
        const active = opt.id === value;
        return (
          <button
            key={opt.id}
            type="button"
            onClick={() => onChange(opt.id)}
            style={{
              backgroundColor: active
                ? tokens.isLight
                  ? '#FFFFFF'
                  : 'rgba(255, 255, 255, 0.18)'
                : 'transparent',
              color: active ? tokens.textPrimary : tokens.textSecondary,
              boxShadow: active
                ? tokens.isLight
                  ? '0 1px 4px rgba(0,0,0,0.10), 0 0.5px 1px rgba(0,0,0,0.06)'
                  : 'inset 0 0.5px 0 rgba(255,255,255,0.22), 0 1px 4px rgba(0,0,0,0.24)'
                : 'none',
            }}
            className={`${
              fullWidth ? 'flex-1 justify-center' : ''
            } px-3.5 py-1.5 rounded-full text-[13px] font-semibold transition-all duration-150 flex items-center gap-1.5 whitespace-nowrap shrink-0`}
          >
            {opt.icon}
            <span className="truncate">{opt.label}</span>
          </button>
        );
      })}
    </div>
  );
}

export const AppleHeaderActionButton: React.FC<{
  label: string;
  icon?: React.ReactNode;
  onClick: () => void;
  tokens: MornyeThemeTokens;
  variant?: 'accent' | 'subtle' | 'solid';
  title?: string;
  iconOnly?: boolean;
}> = ({
  label,
  icon,
  onClick,
  tokens,
  variant = 'subtle',
  title,
  iconOnly = false,
}) => {
  if (variant === 'solid') {
    return (
      <button
        type="button"
        onClick={onClick}
        title={title || label}
        aria-label={label}
        style={{
          backgroundColor: tokens.accentHex,
          color: tokens.onAccentHex,
          boxShadow: 'inset 0 0.5px 0 rgba(255,255,255,0.32), 0 4px 12px rgba(0,0,0,0.22)',
        }}
        className={`${
          iconOnly ? 'w-[38px] h-[38px] justify-center' : 'h-[38px] px-4'
        } rounded-full text-[14px] font-semibold inline-flex items-center gap-1.5 transition-transform duration-150 active:scale-[0.94] hover:brightness-105 whitespace-nowrap shrink-0`}
      >
        {icon}
        {!iconOnly && <span>{label}</span>}
      </button>
    );
  }

  return (
    <button
      type="button"
      onClick={onClick}
      title={title || label}
      aria-label={label}
      style={{
        color: variant === 'accent' ? tokens.accentHex : tokens.textPrimary,
      }}
      className={`${tokens.glassControlClass} ${
        iconOnly ? 'w-[38px] h-[38px] justify-center' : 'h-[38px] px-3.5'
      } rounded-full text-[14px] font-semibold inline-flex items-center gap-1.5 transition-transform duration-150 active:scale-[0.94] whitespace-nowrap shrink-0`}
    >
      {icon}
      {!iconOnly && <span>{label}</span>}
    </button>
  );
};

export const AppleAlertDialog: React.FC<{
  isOpen: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  destructive?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
  tokens: MornyeThemeTokens;
}> = ({
  isOpen,
  title,
  message,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  destructive = false,
  onConfirm,
  onCancel,
  tokens,
}) => {
  if (!isOpen) return null;

  return (
    <div
      className="fixed inset-0 z-[120] flex items-center justify-center p-4 bg-black/50 backdrop-blur-md animate-fade-in"
      onClick={onCancel}
    >
      <div
        className={`w-full max-w-[310px] rounded-[28px] overflow-hidden text-center p-5 space-y-4 ${tokens.glassPopoverClass}`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="px-1 pt-1">
          <h3
            className="text-[17px] font-bold leading-snug tracking-[-0.015em]"
            style={{ color: tokens.textPrimary }}
          >
            {title}
          </h3>
          <p
            className="text-[13.5px] leading-relaxed mt-1.5"
            style={{ color: tokens.textSecondary }}
          >
            {message}
          </p>
        </div>

        <div className="grid grid-cols-2 gap-2.5 pt-1">
          <button
            type="button"
            onClick={onCancel}
            className={`h-[44px] rounded-full text-[15px] font-semibold transition-transform active:scale-[0.96] ${tokens.glassLensClass}`}
            style={{ color: tokens.textPrimary }}
          >
            {cancelLabel}
          </button>
          <button
            type="button"
            onClick={() => {
              onConfirm();
              onCancel();
            }}
            className="h-[44px] rounded-full text-[15px] font-semibold transition-transform active:scale-[0.96]"
            style={{
              backgroundColor: destructive ? '#FF3B30' : tokens.accentHex,
              color: destructive ? '#FFFFFF' : tokens.onAccentHex,
            }}
          >
            {confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
};
