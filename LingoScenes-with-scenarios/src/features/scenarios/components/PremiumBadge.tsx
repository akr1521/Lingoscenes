import React from 'react';
import { View, Text, StyleSheet } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { colors, radius, spacing } from '@/theme';

/** FR-01 §10 State 4 — premium badge shown on locked scenario cards. */
export function PremiumBadge() {
  return (
    <View style={styles.pill} accessibilityLabel="Premium scenario">
      <Ionicons name="lock-closed" size={11} color={colors.secondary} />
      <Text style={styles.text}>Premium</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  pill: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    backgroundColor: colors.secondary + '30',
    paddingHorizontal: spacing.sm,
    paddingVertical: 2,
    borderRadius: radius.full,
  },
  text: { fontSize: 12, fontWeight: '700', color: colors.secondary },
});
