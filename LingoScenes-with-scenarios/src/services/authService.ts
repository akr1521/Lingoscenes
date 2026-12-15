import { supabase } from '@/lib/supabase';
import { isValidEmail } from '@/lib/email';
import type { Profile } from '@/types/database';

export interface AuthResult {
  error: string | null;
  needsEmailConfirmation?: boolean;
  emailNotConfirmed?: boolean;
}

function extractErrorInfo(error: unknown): { message: string; code?: string } {
  if (error instanceof Error) return { message: error.message };
  if (typeof error === 'object' && error !== null) {
    const record = error as { message?: unknown; code?: unknown; error_description?: unknown };
    const message =
      typeof record.message === 'string'
        ? record.message
        : typeof record.error_description === 'string'
          ? record.error_description
          : '';
    const code = typeof record.code === 'string' ? record.code : undefined;
    return { message, code };
  }
  return { message: typeof error === 'string' ? error : '' };
}

function mapAuthError(error: unknown): string {
  const { message, code } = extractErrorInfo(error);
  if (code === 'PGRST205' || message.includes("Could not find the table 'public.profiles'")) {
    return 'Database setup incomplete: the "profiles" table is missing in Supabase. Run the SQL migrations first.';
  }
  if (message.includes('Invalid login credentials')) return 'Incorrect email or password.';
  if (message.includes('User already registered')) return 'An account with this email already exists.';
  if (message.includes('Email not confirmed')) return 'Please confirm your email before logging in.';
  if (message.toLowerCase().includes('password should be at least')) {
    return 'Password must be at least 8 characters.';
  }
  if (message.toLowerCase().includes('network')) return 'Network error — check your connection and try again.';
  if (message.toLowerCase().includes('rate limit') || message.toLowerCase().includes('too many requests') || message.includes('security purposes')) {
    return 'Too many attempts. Please wait a minute and try again.';
  }
  return message || 'Something went wrong. Please try again.';
}

export const authService = {
  async signUp(
    email: string,
    password: string,
    extras?: { displayName?: string; learningLanguage?: string }
  ): Promise<AuthResult> {
    if (!isValidEmail(email)) return { error: 'Enter a valid email address.' };
    if (password.length < 8) return { error: 'Password must be at least 8 characters.' };

    const { data, error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: {
          display_name: extras?.displayName ?? '',
          learning_language: extras?.learningLanguage ?? '',
        },
      },
    });
    if (error) return { error: mapAuthError(error) };

    if (data.user && data.session) {
      await this.ensureProfile(data.user.id, email);
    }

    return { error: null, needsEmailConfirmation: !data.session };
  },

  async signIn(email: string, password: string): Promise<AuthResult> {
    if (!isValidEmail(email)) return { error: 'Enter a valid email address.' };
    if (!password) return { error: 'Please enter your password.' };

    const { data, error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) {
      const { message } = extractErrorInfo(error);
      return {
        error: mapAuthError(error),
        emailNotConfirmed: message.includes('Email not confirmed'),
      };
    }
    if (data.user && data.session) {
      await this.ensureProfile(data.user.id, email);
    }
    return { error: null };
  },

  async resendConfirmation(email: string): Promise<AuthResult> {
    if (!isValidEmail(email)) return { error: 'Enter a valid email address.' };
    const { error } = await supabase.auth.resend({ type: 'signup', email });
    if (error) return { error: mapAuthError(error) };
    return { error: null };
  },

  async signOut(): Promise<AuthResult> {
    const { error } = await supabase.auth.signOut();
    if (error) return { error: mapAuthError(error) };
    return { error: null };
  },

  async resetPassword(email: string): Promise<AuthResult> {
    if (!isValidEmail(email)) return { error: 'Enter a valid email address.' };
    const { error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: 'lingoscenes://reset-password',
    });
    if (error) return { error: mapAuthError(error) };
    return { error: null };
  },

  async getProfile(userId: string): Promise<Profile | null> {
    const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle();
    if (error) {
      console.warn('[authService.getProfile]', error.message);
      return null;
    }
    return (data as Profile) ?? null;
  },

  async ensureProfile(userId: string, email: string): Promise<Profile | null> {
    const { data, error } = await supabase
      .from('profiles')
      .upsert({ id: userId, email }, { onConflict: 'id', ignoreDuplicates: true })
      .select('*')
      .maybeSingle();
    if (error || !data) {
      return this.getProfile(userId);
    }
    return data as Profile;
  },

  async updateProfile(userId: string, updates: Partial<Profile>, fallbackEmail?: string): Promise<AuthResult> {
    const { data, error } = await supabase
      .from('profiles')
      .update(updates)
      .eq('id', userId)
      .select('id')
      .maybeSingle();
    if (error) return { error: mapAuthError(error) };

    if (!data) {
      const { error: upsertError } = await supabase
        .from('profiles')
        .upsert({ id: userId, email: fallbackEmail ?? '', ...updates }, { onConflict: 'id' });
      if (upsertError) return { error: mapAuthError(upsertError) };
    }
    return { error: null };
  },
};
