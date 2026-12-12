import { supabase } from '@/lib/supabase';
import type { UserXpSummary } from '@/types/database';

/**
 * Thin wrapper around the `get_user_xp` RPC (supabase/migrations/0008_xp_engine.sql).
 * Totals are computed server-side from the append-only `user_xp_ledger` —
 * there is no client-writable XP total anywhere, by design.
 */
export const xpService = {
  async getTotal(userId: string): Promise<{ totalXp: number; level: number }> {
    const { data, error } = await supabase.rpc('get_user_xp', { p_user_id: userId });
    if (error) throw error;
    const row: UserXpSummary | undefined = Array.isArray(data) ? data[0] : data;
    return { totalXp: row?.total_xp ?? 0, level: row?.level ?? 1 };
  },
};
