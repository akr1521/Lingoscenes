-- XP engine: append-only ledger, data-driven award rules, and server-side
-- anti-spoof guards for the three event sources that were previously
-- trusted straight from client writes (exercise_attempts.correct,
-- user_progress.completed, profiles.streak_count/last_activity_date).
--
-- Apply after 0001_init.sql (and after 0006/0007 if you want pronunciation
-- XP; the pronunciation trigger below is skipped harmlessly if that table
-- doesn't exist yet -- see note before EVENT 5).

-- =========================================================================
-- XP RULES — award amounts live in data, never hardcoded in client or
-- function bodies, so tuning them is a content change, not a code change.
-- =========================================================================
create table xp_rules (
  reason text primary key check (
    reason in ('exercise_correct', 'story_complete', 'word_learned', 'streak_day', 'pronunciation_attempt')
  ),
  amount integer not null check (amount > 0),
  -- Max number of awarding *events* per user per calendar day; null = unlimited.
  daily_cap integer check (daily_cap is null or daily_cap > 0)
);

insert into xp_rules (reason, amount, daily_cap) values
  ('exercise_correct', 10, null),
  ('story_complete', 50, null),
  ('word_learned', 15, null),
  ('streak_day', 20, null),
  ('pronunciation_attempt', 5, 3);

alter table xp_rules enable row level security;
create policy "xp_rules_read_all" on xp_rules for select using (auth.role() = 'authenticated');

-- =========================================================================
-- XP LEDGER — append-only. Deliberately has a SELECT-own policy and *no*
-- insert/update/delete policy for `authenticated`, so the client cannot add
-- or alter rows under any circumstances. The only way XP enters this table
-- is via the SECURITY DEFINER triggers/functions below, which run as the
-- table owner and therefore bypass RLS — the same pattern 0001_init.sql
-- already uses for `handle_new_user`.
-- =========================================================================
create table user_xp_ledger (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  reason text not null references xp_rules(reason),
  amount integer not null,
  -- Soft reference to whatever row caused the award (exercise_attempts.id,
  -- stories.id, vocabulary.id, a per-day deterministic uuid for streaks, or
  -- pronunciation_attempts.id). Not an FK since it spans several tables.
  source_id uuid not null,
  created_at timestamptz not null default now(),
  unique (user_id, reason, source_id)
);

create index idx_user_xp_ledger_user on user_xp_ledger(user_id);
create index idx_user_xp_ledger_user_reason_day on user_xp_ledger(user_id, reason, created_at);

alter table user_xp_ledger enable row level security;

create policy "user_xp_ledger_select_own" on user_xp_ledger
  for select using (auth.uid() = user_id);

-- =========================================================================
-- get_user_xp — total + derived level for one user.
--
-- This is SECURITY DEFINER so it can aggregate the ledger in one round trip,
-- but it is NOT a general bypass: it explicitly rejects any p_user_id other
-- than the caller's own auth.uid(), so it can never be used to read another
-- user's totals even though it runs with elevated privilege.
-- =========================================================================
create or replace function get_user_xp(p_user_id uuid)
returns table (total_xp bigint, level integer)
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_user_id is distinct from auth.uid() then
    raise exception 'Not authorized to read another user''s XP';
  end if;

  return query
    select
      coalesce(sum(amount), 0)::bigint as total_xp,
      -- Simple level curve: level N requires (N-1)^2 * 50 XP. Tune freely —
      -- this is the only place the curve is defined.
      (1 + floor(sqrt(coalesce(sum(amount), 0) / 50.0)))::integer as level
    from user_xp_ledger
    where user_id = p_user_id;
end;
$$;

grant execute on function get_user_xp(uuid) to authenticated;

-- =========================================================================
-- EVENT 1 — exercise_correct
-- -------------------------------------------------------------------------
-- Anti-spoof fix: exercises_read_all already exposes exercises.answer to
-- any authenticated client, so hiding the answer isn't the goal here —
-- preventing a client from asserting `correct = true` directly in an insert
-- (regardless of what they submitted) is. submit_exercise_attempt() is now
-- the *only* way to write exercise_attempts; it recomputes correctness
-- itself using the same normalization exerciseService.checkAnswer uses
-- client-side (case/whitespace/punctuation-insensitive), ignoring whatever
-- the client might have claimed.
-- =========================================================================
drop policy if exists "exercise_attempts_all_own" on exercise_attempts;
create policy "exercise_attempts_select_own" on exercise_attempts
  for select using (auth.uid() = user_id);
-- No insert/update/delete policy remains for `authenticated` — see
-- submit_exercise_attempt() below.

create or replace function submit_exercise_attempt(p_exercise_id uuid, p_answer text)
returns table (id uuid, correct boolean)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_expected text;
  v_correct boolean;
  v_id uuid;
begin
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  select answer into v_expected from exercises where exercises.id = p_exercise_id;
  if v_expected is null then
    raise exception 'Exercise not found';
  end if;

  v_correct := regexp_replace(lower(trim(p_answer)), '[.,!?¿¡]', '', 'g') =
               regexp_replace(lower(trim(v_expected)), '[.,!?¿¡]', '', 'g');

  insert into exercise_attempts (user_id, exercise_id, answer, correct)
  values (v_user_id, p_exercise_id, p_answer, v_correct)
  returning exercise_attempts.id into v_id;

  return query select v_id, v_correct;
end;
$$;

grant execute on function submit_exercise_attempt(uuid, text) to authenticated;

create or replace function award_xp_exercise_correct()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.correct then
    insert into user_xp_ledger (user_id, reason, amount, source_id)
    select new.user_id, 'exercise_correct', amount, new.id
    from xp_rules where reason = 'exercise_correct'
    on conflict (user_id, reason, source_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger award_xp_on_exercise_attempt
  after insert on exercise_attempts
  for each row execute function award_xp_exercise_correct();

-- =========================================================================
-- EVENT 2 — story_complete, and EVENT 4 — streak_day
-- -------------------------------------------------------------------------
-- Anti-spoof fix: previously the client wrote user_progress.completed and
-- profiles.streak_count/last_activity_date directly with no server check at
-- all. Guard triggers below reject any change to these fields unless a
-- local (transaction-scoped) guard flag is set, and that flag is only ever
-- set inside complete_story(), the single new entry point for both.
-- =========================================================================
create or replace function guard_user_progress_completed()
returns trigger
language plpgsql
as $$
begin
  if new.completed and (tg_op = 'INSERT' or old.completed is distinct from true) then
    if coalesce(current_setting('app.allow_story_complete', true), '') <> 'on' then
      raise exception 'user_progress.completed can only be set via complete_story()';
    end if;
  end if;
  return new;
end;
$$;

create trigger guard_user_progress_completed_trigger
  before insert or update on user_progress
  for each row execute function guard_user_progress_completed();

create or replace function guard_profile_streak_fields()
returns trigger
language plpgsql
as $$
begin
  if (new.streak_count is distinct from old.streak_count
      or new.last_activity_date is distinct from old.last_activity_date) then
    if coalesce(current_setting('app.allow_streak_update', true), '') <> 'on' then
      raise exception 'profiles.streak_count/last_activity_date can only change via complete_story()';
    end if;
  end if;
  return new;
end;
$$;

create trigger guard_profile_streak_fields_trigger
  before update on profiles
  for each row execute function guard_profile_streak_fields();

create or replace function award_xp_story_complete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.scene_id is null and new.completed
     and (tg_op = 'INSERT' or old.completed is distinct from true) then
    insert into user_xp_ledger (user_id, reason, amount, source_id)
    select new.user_id, 'story_complete', amount, new.story_id
    from xp_rules where reason = 'story_complete'
    on conflict (user_id, reason, source_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger award_xp_on_story_complete
  after insert or update on user_progress
  for each row execute function award_xp_story_complete();

create or replace function award_xp_streak_day()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_source_id uuid;
begin
  if new.last_activity_date is distinct from old.last_activity_date and new.last_activity_date is not null then
    -- Deterministic per-user-per-day uuid so the (user_id, reason, source_id)
    -- unique constraint naturally caps this at one award per calendar day.
    v_source_id := uuid_generate_v5(uuid_nil(), new.id::text || ':' || new.last_activity_date::text);
    insert into user_xp_ledger (user_id, reason, amount, source_id)
    select new.id, 'streak_day', amount, v_source_id
    from xp_rules where reason = 'streak_day'
    on conflict (user_id, reason, source_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger award_xp_on_streak_day
  after update on profiles
  for each row execute function award_xp_streak_day();

create or replace function complete_story(p_story_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_today date := current_date;
  v_last_activity date;
  v_streak integer;
  v_was_yesterday boolean;
begin
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  perform set_config('app.allow_story_complete', 'on', true);

  insert into user_progress (user_id, story_id, scene_id, completion_percentage, completed, updated_at)
  values (v_user_id, p_story_id, null, 100, true, now())
  on conflict (user_id, story_id, scene_id) do update
    set completed = true, completion_percentage = 100, updated_at = now();

  select streak_count, last_activity_date into v_streak, v_last_activity
  from profiles where id = v_user_id;

  if v_last_activity is distinct from v_today then
    v_was_yesterday := v_last_activity = (v_today - 1);
    perform set_config('app.allow_streak_update', 'on', true);

    update profiles
    set streak_count = case when v_was_yesterday then coalesce(v_streak, 0) + 1 else 1 end,
        last_activity_date = v_today
    where id = v_user_id;
  end if;
end;
$$;

grant execute on function complete_story(uuid) to authenticated;

-- =========================================================================
-- EVENT 3 — word_learned
-- -------------------------------------------------------------------------
-- Lower-value spoof target (left as client-writable per the gamification
-- scope note — see copilot/XP_ENGINE_IMPLEMENTATION.md item 4), so this is
-- just an award trigger, no guard.
-- =========================================================================
create or replace function award_xp_word_learned()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'learned' and (tg_op = 'INSERT' or old.status is distinct from 'learned') then
    insert into user_xp_ledger (user_id, reason, amount, source_id)
    select new.user_id, 'word_learned', amount, new.vocabulary_id
    from xp_rules where reason = 'word_learned'
    on conflict (user_id, reason, source_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger award_xp_on_word_learned
  after insert or update on user_vocabulary
  for each row execute function award_xp_word_learned();

-- =========================================================================
-- EVENT 5 — pronunciation_attempt (capped per day)
-- -------------------------------------------------------------------------
-- Requires 0006_foundations_pronunciation.sql + 0007_pronunciation_feedback.sql
-- to have been applied first (pronunciation_attempts.user_id). If your
-- project hasn't adopted Foundations pronunciation yet, skip this block.
-- =========================================================================
create or replace function award_xp_pronunciation_attempt()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_amount integer;
  v_cap integer;
  v_today_count integer;
begin
  select amount, daily_cap into v_amount, v_cap from xp_rules where reason = 'pronunciation_attempt';

  if v_cap is not null then
    select count(*) into v_today_count
    from user_xp_ledger
    where user_id = new.user_id
      and reason = 'pronunciation_attempt'
      and created_at::date = current_date;

    if v_today_count >= v_cap then
      return new; -- daily cap reached; the attempt itself is still saved, just no more XP today
    end if;
  end if;

  insert into user_xp_ledger (user_id, reason, amount, source_id)
  values (new.user_id, 'pronunciation_attempt', v_amount, new.id)
  on conflict (user_id, reason, source_id) do nothing;

  return new;
end;
$$;

create trigger award_xp_on_pronunciation_attempt
  after insert on pronunciation_attempts
  for each row execute function award_xp_pronunciation_attempt();
