import React, { useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useQuery } from '@tanstack/react-query';
import { colors, radius, shadow, spacing, typography } from '@/theme';
import { foundationsService } from '@/services/foundationsService';
import { useAudioPlayer } from '@/hooks/useAudioPlayer';
import { LoadingState } from '@/components/LoadingState';
import { ErrorState } from '@/components/ErrorState';

interface MinimalPairTrainerProps {
  language: string;
  userId?: string;
}

export function MinimalPairTrainer({ language, userId }: MinimalPairTrainerProps) {
  const [index, setIndex] = useState(0);
  const [selection, setSelection] = useState<string | null>(null);
  const query = useQuery({
    queryKey: ['minimal-pairs', language],
    queryFn: () => foundationsService.getMinimalPairs(language),
  });
  const pairs = query.data ?? [];
  const pair = pairs[index];
  const audio = useAudioPlayer(pair?.audio_url, { id: `minimal-pair-${pair?.id ?? index}` });

  if (query.isLoading) return <LoadingState label="Loading listening practice…" />;
  if (query.isError) return <ErrorState message="Couldn't load listening practice." onRetry={query.refetch} />;
  if (!pair) return null;

  const answer = async (choice: string) => {
    if (selection) return;
    setSelection(choice);
    if (userId) {
      try {
        await foundationsService.recordMinimalPairAttempt(userId, pair.id, choice, choice === pair.correct_answer);
      } catch (error) {
        console.warn('[MinimalPairTrainer] failed to save attempt', error);
      }
    }
  };
  const next = () => {
    setSelection(null);
    setIndex((current) => (current + 1) % pairs.length);
  };

  return (
    <View style={styles.card}>
      <Text style={styles.title}>Sound contrast practice</Text>
      <Text style={styles.prompt}>{pair.prompt}</Text>
      <Pressable onPress={audio.isPlaying ? audio.pause : audio.replay} style={styles.audioButton} accessibilityLabel="Play sound to identify">
        <Text style={styles.audioLabel}>{audio.isPlaying ? 'Pause sound' : 'Play sound'}</Text>
      </Pressable>
      <View style={styles.choices}>
        {[pair.first_option, pair.second_option].map((choice) => {
          const isCorrect = selection !== null && choice === pair.correct_answer;
          const isWrong = selection === choice && !isCorrect;
          return (
            <Pressable key={choice} onPress={() => answer(choice)} style={[styles.choice, isCorrect && styles.correct, isWrong && styles.wrong]}>
              <Text style={styles.choiceLabel}>{choice}</Text>
            </Pressable>
          );
        })}
      </View>
      {selection ? (
        <>
          <Text style={[styles.feedback, selection === pair.correct_answer ? styles.correctText : styles.wrongText]}>
            {selection === pair.correct_answer ? 'Correct — listen again to reinforce the contrast.' : `Not quite — the sound was ${pair.correct_answer}.`}
          </Text>
          <Pressable onPress={next} style={styles.nextButton}><Text style={styles.nextLabel}>Next contrast</Text></Pressable>
        </>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  card: { alignItems: 'center', backgroundColor: colors.surface, borderColor: colors.borderLight, borderRadius: radius.lg, borderWidth: 1, gap: spacing.md, padding: spacing.lg, ...shadow.sm },
  title: { ...typography.h3 },
  prompt: { ...typography.bodyMuted, textAlign: 'center' },
  audioButton: { backgroundColor: colors.primary, borderRadius: radius.full, paddingHorizontal: spacing.lg, paddingVertical: spacing.sm },
  audioLabel: { ...typography.caption, color: colors.bg, fontWeight: '700' },
  choices: { flexDirection: 'row', gap: spacing.sm, width: '100%' },
  choice: { alignItems: 'center', backgroundColor: colors.surfaceAlt, borderColor: colors.border, borderRadius: radius.md, borderWidth: 1, flex: 1, padding: spacing.md },
  choiceLabel: { ...typography.h2, color: colors.primary },
  correct: { backgroundColor: colors.successLight, borderColor: colors.success },
  wrong: { backgroundColor: colors.dangerLight, borderColor: colors.danger },
  feedback: { ...typography.body, textAlign: 'center' },
  correctText: { color: colors.success },
  wrongText: { color: colors.danger },
  nextButton: { padding: spacing.sm },
  nextLabel: { ...typography.caption, color: colors.primary, fontWeight: '700' },
});
