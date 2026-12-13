import { authService } from '../authService';
import { supabase } from '@/lib/supabase';

jest.mock('@/lib/supabase', () => ({
  supabase: {
    auth: {
      signUp: jest.fn(),
      signInWithPassword: jest.fn(),
      signOut: jest.fn(),
      resetPasswordForEmail: jest.fn(),
    },
    from: jest.fn(),
  },
}));

const mockedAuth = supabase.auth as unknown as {
  signUp: jest.Mock;
};
const mockedFrom = supabase.from as jest.Mock;

describe('authService', () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it('extracts readable message from plain PostgREST error objects instead of [object Object]', async () => {
    const maybeSingle = jest.fn().mockResolvedValueOnce({
      data: null,
      error: {
        code: 'PGRST205',
        details: null,
        hint: null,
        message: "Could not find the table 'public.profiles' in the schema cache",
      },
    });
    const select = jest.fn(() => ({ maybeSingle }));
    const eq = jest.fn(() => ({ select }));
    const update = jest.fn(() => ({ eq }));
    mockedFrom.mockReturnValue({ update });

    const res = await authService.updateProfile('user-1', { daily_goal_minutes: 10 });

    expect(res.error).not.toBe('[object Object]');
    expect(res.error).toContain('Database setup incomplete');
  });

  it('falls back to upsert when updateProfile matches no existing profile row', async () => {
    const maybeSingle = jest.fn().mockResolvedValueOnce({ data: null, error: null });
    const select = jest.fn(() => ({ maybeSingle }));
    const eq = jest.fn(() => ({ select }));
    const update = jest.fn(() => ({ eq }));
    const upsert = jest.fn().mockResolvedValueOnce({ error: null });

    mockedFrom.mockReturnValueOnce({ update }).mockReturnValueOnce({ upsert });

    const res = await authService.updateProfile(
      'user-1',
      { learning_language: 'de', level: 'beginner', daily_goal_minutes: 10, onboarding_completed: true },
      'learner@example.com'
    );

    expect(res.error).toBeNull();
    expect(upsert).toHaveBeenCalledWith(
      {
        id: 'user-1',
        email: 'learner@example.com',
        learning_language: 'de',
        level: 'beginner',
        daily_goal_minutes: 10,
        onboarding_completed: true,
      },
      { onConflict: 'id' }
    );
  });

  it('does not call ensureProfile during signUp when email confirmation is pending (no session)', async () => {
    mockedAuth.signUp.mockResolvedValueOnce({
      data: { user: { id: 'user-2' }, session: null },
      error: null,
    });

    const res = await authService.signUp('new@example.com', 'password123');

    expect(res.error).toBeNull();
    expect(res.needsEmailConfirmation).toBe(true);
    expect(mockedFrom).not.toHaveBeenCalled();
  });
});
