import type { LearningGoal, LearningInterest } from '@/types/database';

export const LANGUAGE_COUNTRY_NAMES: Record<string, string> = {
  de: 'Germany',
  es: 'Spain',
  fr: 'France',
  hi: 'India',
  ja: 'Japan',
};

export const LEARNING_GOAL_OPTIONS: { value: LearningGoal; label: string }[] = [
  { value: 'relationship', label: 'My partner / relationship' },
  { value: 'family', label: 'Family' },
  { value: 'travel', label: 'Travel' },
  { value: 'work', label: 'Work' },
  { value: 'living_abroad', label: 'Living in {country}' },
  { value: 'culture', label: 'Culture' },
  { value: 'curious', label: 'Just curious' },
];

export const LEARNING_INTEREST_OPTIONS: { value: LearningInterest; label: string }[] = [
  { value: 'speaking', label: 'Speaking' },
  { value: 'understanding', label: 'Understanding conversations' },
  { value: 'reading', label: 'Reading' },
  { value: 'vocabulary', label: 'Vocabulary' },
  { value: 'pronunciation', label: 'Pronunciation' },
];

export function getLearningGoalOptions(languageCode: string): { value: LearningGoal; label: string }[] {
  const country = LANGUAGE_COUNTRY_NAMES[languageCode] ?? 'the country';

  return LEARNING_GOAL_OPTIONS.map((option) =>
    option.value === 'living_abroad' ? { ...option, label: `Living in ${country}` } : option
  );
}
