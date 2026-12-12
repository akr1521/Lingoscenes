import React, { useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useAudioPlayer } from '@/hooks/useAudioPlayer';
import { usePronunciationRecorder } from '@/hooks/usePronunciationRecorder';
import { colors, radius, spacing, typography } from '@/theme';
import { foundationsService } from '@/services/foundationsService';
import { useAuthStore } from '@/store/authStore';

interface PronunciationRecorderProps {
  nativeAudioUrl: string | null;
  label: string;
  language: string;
  contentType: 'alphabet' | 'phrase';
  contentId: string;
}

/** Records locally and uses the shared player for an A/B comparison with native audio. */
export function PronunciationRecorder({ nativeAudioUrl, label, language, contentType, contentId }: PronunciationRecorderProps) {
  const recorder = usePronunciationRecorder();
  const userId = useAuthStore((state) => state.session?.user.id);
  const nativeAudio = useAudioPlayer(nativeAudioUrl, { id: `native-compare-${label}` });
  const recordingAudio = useAudioPlayer(recorder.recordingUri, { id: `recording-compare-${label}` });
  const [selfRating, setSelfRating] = useState(3);
  const [isSaving, setIsSaving] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [saved, setSaved] = useState(false);

  const startOrStopRecording = async () => {
    if (recorder.state === 'recording') {
      await recorder.stopRecording();
      return;
    }
    setSaved(false);
    setSaveError(null);
    await recorder.startRecording();
  };

  const saveRecording = async () => {
    if (!userId || !recorder.recordingUri) return;
    setIsSaving(true);
    setSaveError(null);
    try {
      const storagePath = await foundationsService.uploadPronunciationClip(userId, recorder.recordingUri, contentType, contentId);
      await foundationsService.savePronunciationAttempt({
        userId,
        language,
        contentType,
        contentId,
        storagePath,
        selfRating,
        durationMillis: recorder.durationMillis,
      });
      setSaved(true);
    } catch (error) {
      console.warn('[PronunciationRecorder] failed to save recording', error);
      setSaveError('Your recording could not be saved. Please try again.');
    } finally {
      setIsSaving(false);
    }
  };

  return (
    <View style={styles.wrap}>
      <Text style={styles.heading}>Compare your pronunciation</Text>
      <View style={styles.actions}>
        {nativeAudioUrl ? (
          <Pressable
            onPress={nativeAudio.isPlaying ? nativeAudio.pause : nativeAudio.replay}
            style={styles.secondaryButton}
            accessibilityLabel={`Play native pronunciation for ${label}`}
          >
            <Text style={styles.secondaryLabel}>{nativeAudio.isPlaying ? 'Pause native' : 'Play native'}</Text>
          </Pressable>
        ) : null}
        <Pressable
          onPress={startOrStopRecording}
          style={[styles.recordButton, recorder.state === 'recording' && styles.stopButton]}
          accessibilityLabel={recorder.state === 'recording' ? 'Stop recording' : `Record your pronunciation of ${label}`}
        >
          <Text style={styles.recordLabel}>{recorder.state === 'recording' ? 'Stop recording' : 'Record yours'}</Text>
        </Pressable>
        {recorder.recordingUri ? (
          <Pressable
            onPress={recordingAudio.isPlaying ? recordingAudio.pause : recordingAudio.replay}
            style={styles.secondaryButton}
            accessibilityLabel="Play your recording"
          >
            <Text style={styles.secondaryLabel}>{recordingAudio.isPlaying ? 'Pause yours' : 'Play yours'}</Text>
          </Pressable>
        ) : null}
      </View>
      {recorder.recordingUri && userId ? (
        <View style={styles.saveWrap}>
          <Text style={styles.ratingLabel}>How did that feel?</Text>
          <View style={styles.ratings}>
            {[1, 2, 3, 4, 5].map((rating) => (
              <Pressable key={rating} onPress={() => setSelfRating(rating)} style={[styles.rating, selfRating === rating && styles.ratingActive]}>
                <Text style={[styles.ratingLabel, selfRating === rating && styles.ratingLabelActive]}>{rating}</Text>
              </Pressable>
            ))}
          </View>
          <Pressable onPress={saveRecording} disabled={isSaving || saved} style={[styles.saveButton, (isSaving || saved) && styles.saveDisabled]}>
            <Text style={styles.saveLabel}>{saved ? 'Saved to practice history' : isSaving ? 'Saving…' : 'Save recording'}</Text>
          </Pressable>
        </View>
      ) : null}
      {recorder.error || saveError ? <Text style={styles.error}>{recorder.error ?? saveError}</Text> : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { alignItems: 'center', gap: spacing.sm, marginTop: spacing.sm },
  heading: { ...typography.caption, color: colors.textMuted, fontWeight: '700' },
  actions: { alignItems: 'center', flexDirection: 'row', flexWrap: 'wrap', gap: spacing.xs, justifyContent: 'center' },
  recordButton: { backgroundColor: colors.primary, borderRadius: radius.full, paddingHorizontal: spacing.md, paddingVertical: spacing.sm },
  stopButton: { backgroundColor: colors.danger },
  recordLabel: { ...typography.caption, color: colors.bg, fontWeight: '700' },
  secondaryButton: { backgroundColor: colors.surface, borderColor: colors.border, borderRadius: radius.full, borderWidth: 1, paddingHorizontal: spacing.md, paddingVertical: spacing.sm },
  secondaryLabel: { ...typography.caption, color: colors.primary, fontWeight: '700' },
  error: { ...typography.caption, color: colors.danger, textAlign: 'center' },
  saveWrap: { alignItems: 'center', gap: spacing.xs },
  ratingLabel: { ...typography.caption, color: colors.textMuted, fontWeight: '700' },
  ratings: { flexDirection: 'row', gap: spacing.xs },
  rating: { alignItems: 'center', borderColor: colors.border, borderRadius: radius.full, borderWidth: 1, height: 28, justifyContent: 'center', width: 28 },
  ratingActive: { backgroundColor: colors.primary, borderColor: colors.primary },
  ratingLabelActive: { color: colors.bg },
  saveButton: { backgroundColor: colors.secondary, borderRadius: radius.full, paddingHorizontal: spacing.md, paddingVertical: spacing.sm },
  saveDisabled: { opacity: 0.6 },
  saveLabel: { ...typography.caption, color: colors.bg, fontWeight: '700' },
});
