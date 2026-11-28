import React, { useState } from 'react';
import {
  Disc3,
  FolderPlus,
  HardDrive,
  Infinity as InfinityIcon,
  Languages,
  Moon,
  Palette,
  RotateCcw,
  Sliders,
  Sun,
  Trash2,
  Volume2,
  Waves,
} from 'lucide-react';
import { AudioQualityTier, AuricSettings } from '../types/auric';
import { EQ_PRESETS } from '../data/referenceLibrary';
import {
  AppleAlertDialog,
  MornyeCardGroup,
  MornyePageHeader,
  MornyePillSelector,
  MornyeRow,
  MornyeSectionHeader,
  MornyeSwitch,
  MornyeThemeTokens,
} from './MornyeDesignSystem';

interface MornyeSettingsViewsProps {
  settings: AuricSettings;
  onUpdateSettings: (patch: Partial<AuricSettings>) => void;
  onResetAllSettings: () => void;
  onClearCache: () => void;
  onTriggerImportFiles: () => void;
  onOpenEqualizer: () => void;
  tokens: MornyeThemeTokens;
  libraryStats: {
    trackCount: number;
    totalSizeMb: number;
  };
}

export const MornyeSettingsViews: React.FC<MornyeSettingsViewsProps> = ({
  settings,
  onUpdateSettings,
  onResetAllSettings,
  onClearCache,
  onTriggerImportFiles,
  onOpenEqualizer,
  tokens,
  libraryStats,
}) => {
  const [confirmDialog, setConfirmDialog] = useState<'reset' | 'clearCache' | null>(null);

  const audioQualityDescription: Record<AudioQualityTier, string> = {
    highEfficiency: 'Balanced bandwidth for effortless everyday listening',
    lossless: 'ALAC / FLAC up to 24-bit/48 kHz for studio clarity',
    hiResLossless: 'Full studio master resolution up to 24-bit/192 kHz',
  };

  return (
    <div className="max-w-2xl mx-auto pb-16 animate-fade-in">
      <MornyePageHeader title="Settings" tokens={tokens} />

      {/* Audio Quality */}
      <MornyeSectionHeader label="Audio" tokens={tokens} />
      <MornyeCardGroup tokens={tokens} insetDivider>
        <MornyeRow
          icon={<Disc3 className="w-[17px] h-[17px]" />}
          iconBgHex="#FA2D48"
          title="Audio Quality"
          subtitle={audioQualityDescription[settings.audioQuality]}
          tokens={tokens}
          bottomContent={
            <MornyePillSelector<AudioQualityTier>
              fullWidth
              value={settings.audioQuality}
              onChange={(audioQuality) => onUpdateSettings({ audioQuality })}
              tokens={tokens}
              options={[
                { id: 'highEfficiency', label: 'Standard' },
                { id: 'lossless', label: 'Lossless' },
                { id: 'hiResLossless', label: 'Hi-Res' },
              ]}
            />
          }
        />
        <MornyeRow
          icon={<Sliders className="w-[17px] h-[17px]" />}
          iconBgHex="#5E5CE6"
          title="Equalizer"
          rightText={
            settings.eqEnabled ? EQ_PRESETS[settings.eqPreset].label : 'Off'
          }
          showChevron
          onClick={onOpenEqualizer}
          tokens={tokens}
        />
        <MornyeRow
          icon={<Volume2 className="w-[17px] h-[17px]" />}
          iconBgHex="#30D158"
          title="Sound Check"
          subtitle="Automatically balance volume levels across songs"
          rightElement={
            <MornyeSwitch
              checked={settings.soundCheck}
              onChange={(soundCheck) => onUpdateSettings({ soundCheck })}
              accentHex={tokens.accentHex}
              label="Sound Check"
            />
          }
          tokens={tokens}
        />
        <MornyeRow
          icon={<Waves className="w-[17px] h-[17px]" />}
          iconBgHex="#0A84FF"
          title="Crossfade"
          subtitle="Smoothly fade between consecutive songs"
          tokens={tokens}
          bottomContent={
            <MornyePillSelector
              fullWidth
              value={String(settings.crossfadeSeconds)}
              onChange={(val) =>
                onUpdateSettings({ crossfadeSeconds: Number(val) })
              }
              tokens={tokens}
              options={[
                { id: '0', label: 'Off' },
                { id: '4', label: '4s' },
                { id: '8', label: '8s' },
                { id: '12', label: '12s' },
              ]}
            />
          }
        />
      </MornyeCardGroup>

      {/* Playback */}
      <MornyeSectionHeader label="Playback" tokens={tokens} />
      <MornyeCardGroup tokens={tokens} insetDivider>
        <MornyeRow
          icon={<InfinityIcon className="w-[17px] h-[17px]" />}
          iconBgHex="#FF9F0A"
          title="AutoPlay"
          subtitle="Keep playing similar music when your queue ends"
          rightElement={
            <MornyeSwitch
              checked={settings.autoPlay}
              onChange={(autoPlay) => onUpdateSettings({ autoPlay })}
              accentHex={tokens.accentHex}
              label="AutoPlay"
            />
          }
          tokens={tokens}
        />
        <MornyeRow
          icon={<Disc3 className="w-[17px] h-[17px]" />}
          iconBgHex="#64D2FF"
          title="Gapless Playback"
          subtitle="Seamless transitions for albums and live recordings"
          rightElement={
            <MornyeSwitch
              checked={settings.gaplessPlayback}
              onChange={(gaplessPlayback) =>
                onUpdateSettings({ gaplessPlayback })
              }
              accentHex={tokens.accentHex}
              label="Gapless Playback"
            />
          }
          tokens={tokens}
        />
        <MornyeRow
          icon={<Languages className="w-[17px] h-[17px]" />}
          iconBgHex="#BF5AF2"
          title="Lyrics Translations"
          subtitle="Show translated verses alongside synced lyrics"
          rightElement={
            <MornyeSwitch
              checked={settings.showLyricsTranslation}
              onChange={(showLyricsTranslation) =>
                onUpdateSettings({ showLyricsTranslation })
              }
              accentHex={tokens.accentHex}
              label="Lyrics Translations"
            />
          }
          tokens={tokens}
        />
      </MornyeCardGroup>

      {/* Library & Downloads */}
      <MornyeSectionHeader label="Library & Offline Files" tokens={tokens} />
      <MornyeCardGroup tokens={tokens} insetDivider>
        <MornyeRow
          icon={<FolderPlus className="w-[17px] h-[17px]" />}
          iconBgHex="#FA2D48"
          title="Import Local Music"
          subtitle="Add FLAC, ALAC, WAV, or MP3 files from your device"
          showChevron
          onClick={onTriggerImportFiles}
          tokens={tokens}
        />
        <MornyeRow
          icon={<HardDrive className="w-[17px] h-[17px]" />}
          iconBgHex="#8E8E93"
          title="Downloaded Library"
          subtitle={`${libraryStats.trackCount} songs stored`}
          rightText={`${libraryStats.totalSizeMb.toFixed(0)} MB`}
          tokens={tokens}
        />
        <MornyeRow
          icon={<Trash2 className="w-[17px] h-[17px]" />}
          iconBgHex="#FF453A"
          title="Clear Audio & Lyrics Cache"
          subtitle="Free temporary playback buffers without removing songs"
          onClick={() => setConfirmDialog('clearCache')}
          danger
          tokens={tokens}
        />
      </MornyeCardGroup>

      {/* Appearance */}
      <MornyeSectionHeader label="Appearance" tokens={tokens} />
      <MornyeCardGroup tokens={tokens} insetDivider>
        <MornyeRow
          icon={
            settings.themeMode === 'appleLight' ? (
              <Sun className="w-[17px] h-[17px]" />
            ) : (
              <Moon className="w-[17px] h-[17px]" />
            )
          }
          iconBgHex="#FF9F0A"
          title="Theme"
          tokens={tokens}
          bottomContent={
            <MornyePillSelector
              fullWidth
              value={settings.themeMode}
              onChange={(themeMode) => onUpdateSettings({ themeMode })}
              tokens={tokens}
              options={[
                { id: 'appleDark', label: 'Dark', icon: <Moon className="w-3.5 h-3.5" /> },
                { id: 'appleLight', label: 'Light', icon: <Sun className="w-3.5 h-3.5" /> },
              ]}
            />
          }
        />
        <MornyeRow
          icon={<Palette className="w-[17px] h-[17px]" />}
          iconBgHex="#FF375F"
          title="Ambient Artwork Glow"
          subtitle="Subtle color adaptation from the album currently playing"
          rightElement={
            <MornyeSwitch
              checked={settings.dynamicArtworkTint}
              onChange={(dynamicArtworkTint) =>
                onUpdateSettings({ dynamicArtworkTint })
              }
              accentHex={tokens.accentHex}
              label="Ambient Artwork Glow"
            />
          }
          tokens={tokens}
        />
      </MornyeCardGroup>

      {/* About */}
      <MornyeSectionHeader label="About" tokens={tokens} />
      <MornyeCardGroup tokens={tokens} insetDivider>
        <MornyeRow
          title="Auric Music"
          rightText="Version 1.0"
          tokens={tokens}
        />
        <MornyeRow
          icon={<RotateCcw className="w-[17px] h-[17px]" />}
          title="Reset Settings"
          onClick={() => setConfirmDialog('reset')}
          danger
          tokens={tokens}
        />
      </MornyeCardGroup>

      <AppleAlertDialog
        isOpen={confirmDialog === 'clearCache'}
        title="Clear Cache?"
        message="Temporary audio and lyrics caches will be cleared. Your songs, playlists, and favorites remain untouched."
        confirmLabel="Clear"
        destructive
        onConfirm={onClearCache}
        onCancel={() => setConfirmDialog(null)}
        tokens={tokens}
      />

      <AppleAlertDialog
        isOpen={confirmDialog === 'reset'}
        title="Reset Settings?"
        message="Audio quality, equalizer, and appearance preferences will return to their defaults."
        confirmLabel="Reset"
        destructive
        onConfirm={onResetAllSettings}
        onCancel={() => setConfirmDialog(null)}
        tokens={tokens}
      />
    </div>
  );
};
