import React, { useState } from 'react';
import { ScrollView, StyleSheet, Text, View } from 'react-native';
import { Stack, useRouter } from 'expo-router';
import { useQueryClient } from '@tanstack/react-query';
import { colors, spacing, typography } from '@/theme';
import { useAuthStore } from '@/store/authStore';
import { SurvivalPhraseList } from '@/components/SurvivalPhraseList';
import { Button } from '@/components/Button';
import { foundationsService } from '@/services/foundationsService';

export default function FoundationsPhrasesScreen() {
  const router = useRouter();
  const profile = useAuthStore((s) => s.profile);
  const queryClient = useQueryClient();
  const language = profile?.learning_language ?? 'de';
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const markComplete = async () => {
    if (!profile?.id) return;
    setSaving(true);
    setError(null);
    try {
      await foundationsService.completePhrases(profile.id, language);
      await queryClient.invalidateQueries({ queryKey: ['foundations-progress', profile.id, language] });
      router.back();
    } catch {
      setError('Could not save progress. Please try again.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <View style={styles.screen}>
      <Stack.Screen options={{ headerShown: true, title: 'Survival phrases' }} />
      <ScrollView contentContainerStyle={styles.content}>
        <SurvivalPhraseList language={language} />
      </ScrollView>
      <View style={styles.footer}>
        {error && <Text style={styles.error}>{error}</Text>}
        <Button label="Mark as learned" onPress={markComplete} loading={saving} disabled={saving} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.bg },
  content: { padding: spacing.lg },
  footer: { padding: spacing.lg, borderTopWidth: 1, borderTopColor: colors.border, gap: spacing.sm },
  error: { ...typography.caption, color: colors.danger, textAlign: 'center' },
});
