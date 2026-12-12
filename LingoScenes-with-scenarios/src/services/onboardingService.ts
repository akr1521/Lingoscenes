import { apiClient } from '@/lib/apiClient';
import type { Difficulty, LearningGoal, LearningInterest, Profile } from '@/types/database';

export interface OnboardingProfileUpdate {
  displayName?: string;
  nativeLanguage?: string;
  learningLanguage?: string;
  level?: Difficulty;
  dailyGoalMinutes?: number;
  learningGoal?: LearningGoal;
  learningInterests?: LearningInterest[];
}

/** Onboarding profile reads/writes that flow through the Express API gateway. */
export const onboardingService = {
  async getProfile(): Promise<Profile> {
    return apiClient.get<Profile>('/profile');
  },

  async updateProfile(partial: OnboardingProfileUpdate): Promise<{ profile: Profile }> {
    return apiClient.patch<{ profile: Profile }>('/profile', partial);
  },

  async completeOnboarding(partial?: OnboardingProfileUpdate): Promise<{ profile: Profile }> {
    return apiClient.post<{ profile: Profile }>('/onboarding/complete', partial);
  },
};
