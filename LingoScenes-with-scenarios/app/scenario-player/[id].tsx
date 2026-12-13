import React, { useMemo, useState } from 'react';
import { View, Text, StyleSheet, ScrollView, Pressable, Alert } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { Ionicons } from '@expo/vector-icons';
import { colors, radius, spacing, typography, shadow } from '@/theme';
import { Button } from '@/components/Button';
import { ProgressBar } from '@/components/ProgressBar';
import { LoadingState } from '@/components/LoadingState';
import { ErrorState } from '@/components/ErrorState';
import { DifficultyBadge } from '@/features/scenarios/components/DifficultyBadge';
import { useScenario, useCompleteScenario } from '@/features/scenarios/hooks/useScenario';

export default function ScenarioPlayerRoute() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { data: scenario, isLoading, error, refetch } = useScenario(id);
  const completeMutation = useCompleteScenario();
  const [checked, setChecked] = useState<Set<number>>(new Set());
  const [justCompleted, setJustCompleted] = useState(false);

  const objectives = useMemo(() => scenario?.objectives ?? [], [scenario]);
  const total = objectives.length;
  const tickedCount = checked.size;
  const allChecked = total === 0 || tickedCount >= total;
  const scenarioCompleted = scenario?.progress?.status === 'COMPLETED' || justCompleted;

  if (isLoading) return <LoadingState label="Preparing your scenario…" />;
  if (error || !scenario) {
    return <ErrorState message="Unable to load this scenario." onRetry={refetch} />;
  }

  const locked = scenario.access.isPremium && !scenario.access.isUnlocked;

  if (locked) {
    return (
      <View style={styles.centered}>
        <View style={[styles.stateIcon, { backgroundColor: colors.secondary + '18' }]}>
          <Ionicons name="lock-closed" size={36} color={colors.secondary} />
        </View>
        <Text style={styles.stateTitle}>Premium scenario</Text>
        <Text style={styles.stateSubtitle}>
          This scene is for Premium members. Upgrade to unlock it, or pick a free scenario from Learn.
        </Text>
        <Button label="Back to Learn" onPress={() => router.replace('/(tabs)/learn')} style={styles.stretch} />
      </View>
    );
  }

  const toggleObjective = (index: number) => {
    setChecked((prev) => {
      const next = new Set(prev);
      if (next.has(index)) next.delete(index);
      else next.add(index);
      return next;
    });
  };

  const handleComplete = () => {
    completeMutation.mutate(scenario.id, {
      onSuccess: () => setJustCompleted(true),
      onError: () => Alert.alert('Unable to complete', 'Something went wrong saving your progress. Please try again.'),
    });
  };

  if (scenarioCompleted) {
    return (
      <View style={styles.centered}>
        <View style={[styles.stateIcon, { backgroundColor: colors.successLight }]}>
          <Ionicons name="trophy" size={40} color={colors.success} />
        </View>
        <Text style={styles.stateTitle}>Scenario complete</Text>
        <Text style={styles.stateSubtitle}>
          Nice work finishing “{scenario.title}”. Your progress has been saved.
        </Text>
        <Button label="Back to Learn" onPress={() => router.replace('/(tabs)/learn')} style={styles.stretch} />
        <Button
          label="Practice objectives again"
          variant="secondary"
          onPress={() => {
            setJustCompleted(false);
            setChecked(new Set());
          }}
          style={styles.stretch}
        />
      </View>
    );
  }

  const progressPct = scenario.progress?.percentage ?? 0;

  return (
    <View style={styles.screen}>
      <View style={styles.topBar}>
        <Pressable onPress={() => router.back()} accessibilityLabel="Close scenario" accessibilityRole="button" hitSlop={8}>
          <Ionicons name="close" size={22} color={colors.textSecondary} />
        </Pressable>
        <Text style={styles.topBarTitle}>Scenario</Text>
        <View style={{ width: 22 }} />
      </View>

      <ScrollView contentContainerStyle={styles.content} showsVerticalScrollIndicator={false}>
        <View style={styles.hero}>
          <View style={[styles.heroIcon, { backgroundColor: colors.primary + '1A' }]}>
            <Ionicons name="film" size={28} color={colors.primary} />
          </View>
          <View style={{ flex: 1 }}>
            <Text style={styles.title}>{scenario.title}</Text>
            <View style={styles.metaRow}>
              <DifficultyBadge level={scenario.level} />
              <Ionicons name="time-outline" size={13} color={colors.textMuted} />
              <Text style={styles.meta}>{scenario.durationMinutes} min</Text>
            </View>
          </View>
        </View>

        {progressPct > 0 && (
          <View style={styles.progressCard}>
            <View style={styles.progressHeader}>
              <Text style={styles.progressLabel}>Your progress</Text>
              <Text style={styles.progressValue}>{Math.round(progressPct)}%</Text>
            </View>
            <ProgressBar progress={progressPct} height={6} />
          </View>
        )}

        <View style={styles.checklistCard}>
          <View style={styles.checklistHeader}>
            <Text style={styles.sectionTitle}>Practice checklist</Text>
            <Text style={styles.progressValue}>
              {tickedCount}/{total}
            </Text>
          </View>
          <Text style={styles.sectionHint}>Tick each goal once you've practiced it.</Text>

          {objectives.length === 0 ? (
            <Text style={styles.sectionHint}>No objectives were provided for this scenario.</Text>
          ) : (
            objectives.map((objective, i) => {
              const isChecked = checked.has(i);
              return (
                <Pressable
                  key={i}
                  onPress={() => toggleObjective(i)}
                  accessibilityRole="checkbox"
                  accessibilityState={{ checked: isChecked }}
                  accessibilityLabel={objective}
                  style={({ pressed }) => [styles.objectiveRow, pressed && { opacity: 0.7 }]}
                >
                  <Ionicons
                    name={isChecked ? 'checkmark-circle' : 'ellipse-outline'}
                    size={24}
                    color={isChecked ? colors.success : colors.textMuted}
                  />
                  <Text style={[styles.objectiveText, isChecked && styles.objectiveDone]}>{objective}</Text>
                </Pressable>
              );
            })
          )}

          {total > 0 && (
            <View style={styles.checklistProgress}>
              <ProgressBar progress={total === 0 ? 0 : (tickedCount / total) * 100} height={5} />
            </View>
          )}
        </View>

        <View style={styles.statsRow}>
          <Stat icon="chatbubbles-outline" label="Interactions" value={scenario.stats?.interactionCount ?? 0} />
          <Stat icon="text-outline" label="Phrases" value={scenario.stats?.phraseCount ?? 0} />
          <Stat icon="globe-outline" label="Cultural notes" value={scenario.stats?.culturalNoteCount ?? 0} />
        </View>
      </ScrollView>

      <View style={styles.footer}>
        {total > 0 && !allChecked && (
          <Text style={styles.footerHint}>Tick all objectives to finish this scenario.</Text>
        )}
        <Button
          label="Complete scenario"
          onPress={handleComplete}
          loading={completeMutation.isPending}
          disabled={!allChecked || completeMutation.isPending}
        />
      </View>
    </View>
  );
}

function Stat({ icon, label, value }: { icon: keyof typeof Ionicons.glyphMap; label: string; value: number }) {
  return (
    <View style={styles.stat}>
      <Ionicons name={icon} size={18} color={colors.primary} />
      <Text style={styles.statValue}>{value}</Text>
      <Text style={styles.statLabel}>{label}</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.bgWarm },
  topBar: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: spacing.lg,
    paddingVertical: spacing.md,
  },
  topBarTitle: { ...typography.caption, fontWeight: '700', textTransform: 'uppercase', letterSpacing: 1 },
  content: { padding: spacing.lg, paddingTop: 0, paddingBottom: spacing.xxl, gap: spacing.md },
  hero: { flexDirection: 'row', alignItems: 'center', gap: spacing.md },
  heroIcon: { width: 56, height: 56, borderRadius: radius.lg, alignItems: 'center', justifyContent: 'center' },
  title: { ...typography.h1, fontSize: 24 },
  metaRow: { flexDirection: 'row', alignItems: 'center', gap: spacing.xs, marginTop: spacing.xs },
  meta: { ...typography.caption },
  progressCard: {
    backgroundColor: colors.surface,
    borderRadius: radius.lg,
    padding: spacing.md,
    borderWidth: 1,
    borderColor: colors.borderLight,
    gap: spacing.sm,
    ...shadow.sm,
  },
  progressHeader: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  progressLabel: { ...typography.caption, fontWeight: '600' },
  progressValue: { ...typography.caption, color: colors.primary, fontWeight: '800' },
  checklistCard: {
    backgroundColor: colors.surface,
    borderRadius: radius.lg,
    padding: spacing.lg,
    borderWidth: 1,
    borderColor: colors.borderLight,
    gap: spacing.sm,
    ...shadow.sm,
  },
  checklistHeader: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  sectionTitle: { ...typography.h2, fontSize: 18 },
  sectionHint: { ...typography.caption, marginTop: -spacing.xs },
  objectiveRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: spacing.sm,
    paddingVertical: spacing.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderLight,
  },
  objectiveText: { ...typography.body, flex: 1 },
  objectiveDone: { color: colors.textMuted, textDecorationLine: 'line-through' },
  checklistProgress: { marginTop: spacing.xs },
  statsRow: { flexDirection: 'row', gap: spacing.sm },
  stat: {
    flex: 1,
    alignItems: 'center',
    gap: 2,
    backgroundColor: colors.surface,
    borderRadius: radius.md,
    paddingVertical: spacing.md,
    borderWidth: 1,
    borderColor: colors.borderLight,
  },
  statValue: { ...typography.h3 },
  statLabel: { ...typography.caption, fontSize: 11, textAlign: 'center' },
  footer: {
    padding: spacing.lg,
    borderTopWidth: 1,
    borderTopColor: colors.border,
    backgroundColor: colors.bg,
    gap: spacing.sm,
  },
  footerHint: { ...typography.caption, textAlign: 'center' },
  centered: {
    flex: 1,
    backgroundColor: colors.bgWarm,
    alignItems: 'center',
    justifyContent: 'center',
    padding: spacing.xl,
    gap: spacing.sm,
  },
  stateIcon: { width: 80, height: 80, borderRadius: 40, alignItems: 'center', justifyContent: 'center', marginBottom: spacing.sm },
  stateTitle: { ...typography.h1, textAlign: 'center' },
  stateSubtitle: { ...typography.bodyMuted, textAlign: 'center' },
  stretch: { alignSelf: 'stretch', marginTop: spacing.md },
});
