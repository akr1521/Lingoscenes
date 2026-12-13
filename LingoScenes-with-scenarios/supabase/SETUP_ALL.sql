-- =========================================================================
-- LingoScenes — Combined Schema Migrations & Seed Data
-- =========================================================================


-- >>> BEGIN migrations/0001_init.sql >>>
-- LingoScenes database schema
-- Run this in the Supabase SQL editor, or via `supabase db push` / migrations.

create extension if not exists "uuid-ossp";

-- =========================================================================
-- ENUMS
-- =========================================================================
create type difficulty_level as enum ('beginner', 'intermediate', 'advanced');
create type exercise_type as enum (
  'multiple_choice', 'translation', 'listening', 'vocabulary',
  'fill_blank', 'word_order', 'pronunciation'
);
create type vocab_status as enum ('new', 'learning', 'reviewing', 'learned');

-- =========================================================================
-- TABLES
-- =========================================================================

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  display_name text,
  avatar_url text,
  native_language text,
  learning_language text,
  level difficulty_level,
  daily_goal_minutes integer not null default 10,
  streak_count integer not null default 0,
  last_activity_date date,
  onboarding_completed boolean not null default false,
  created_at timestamptz not null default now()
);

create table courses (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  language text not null,
  description text,
  level difficulty_level not null,
  created_at timestamptz not null default now()
);

create table stories (
  id uuid primary key default uuid_generate_v4(),
  course_id uuid not null references courses(id) on delete cascade,
  title text not null,
  description text,
  difficulty difficulty_level not null,
  topic text,
  thumbnail_url text,
  duration_minutes integer not null default 5,
  order_index integer not null default 0,
  created_at timestamptz not null default now()
);

create table story_scenes (
  id uuid primary key default uuid_generate_v4(),
  story_id uuid not null references stories(id) on delete cascade,
  order_index integer not null default 0,
  character text not null,
  dialogue text not null,
  translation text not null,
  audio_url text,
  video_url text,
  created_at timestamptz not null default now()
);

create table vocabulary (
  id uuid primary key default uuid_generate_v4(),
  word text not null,
  translation text not null,
  pronunciation text,
  part_of_speech text,
  example_sentence text,
  audio_url text,
  language text not null,
  created_at timestamptz not null default now()
);

create table user_vocabulary (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  vocabulary_id uuid not null references vocabulary(id) on delete cascade,
  status vocab_status not null default 'new',
  review_count integer not null default 0,
  last_reviewed_at timestamptz,
  next_review_at timestamptz default now(),
  created_at timestamptz not null default now(),
  unique (user_id, vocabulary_id)
);

create table exercises (
  id uuid primary key default uuid_generate_v4(),
  story_id uuid not null references stories(id) on delete cascade,
  scene_id uuid references story_scenes(id) on delete set null,
  type exercise_type not null,
  question text not null,
  answer text not null,
  options text[],
  explanation text,
  audio_url text,
  order_index integer not null default 0
);

create table user_progress (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  story_id uuid not null references stories(id) on delete cascade,
  scene_id uuid references story_scenes(id) on delete cascade,
  completion_percentage integer not null default 0 check (completion_percentage between 0 and 100),
  completed boolean not null default false,
  last_position integer not null default 0,
  updated_at timestamptz not null default now(),
  unique (user_id, story_id, scene_id)
);

create table exercise_attempts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  exercise_id uuid not null references exercises(id) on delete cascade,
  answer text not null,
  correct boolean not null,
  created_at timestamptz not null default now()
);

create table learning_sessions (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  duration_seconds integer
);

-- =========================================================================
-- INDEXES
-- =========================================================================
create index idx_stories_course on stories(course_id);
create index idx_stories_difficulty on stories(difficulty);
create index idx_scenes_story on story_scenes(story_id, order_index);
create index idx_exercises_story on exercises(story_id, order_index);
create index idx_user_vocab_user on user_vocabulary(user_id);
create index idx_user_vocab_next_review on user_vocabulary(user_id, next_review_at);
create index idx_user_progress_user on user_progress(user_id);
create index idx_user_progress_story on user_progress(user_id, story_id);
create index idx_exercise_attempts_user on exercise_attempts(user_id);
create index idx_learning_sessions_user on learning_sessions(user_id, started_at);
create index idx_vocabulary_word_lang on vocabulary(lower(word), language);

-- =========================================================================
-- TRIGGER: auto-create a profile row when a new auth user signs up
-- =========================================================================
create function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email)
  values (new.id, coalesce(new.email, ''))
  on conflict (id) do nothing;
  return new;
end;
$$ language plpgsql security definer set search_path = public;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

revoke all on function public.handle_new_user() from public, anon, authenticated;

-- Backfill profiles for any auth.users created before this migration was run.
insert into public.profiles (id, email)
select id, coalesce(email, '')
from auth.users
on conflict (id) do nothing;

-- =========================================================================
-- ROW LEVEL SECURITY
-- =========================================================================
alter table profiles enable row level security;
alter table courses enable row level security;
alter table stories enable row level security;
alter table story_scenes enable row level security;
alter table vocabulary enable row level security;
alter table user_vocabulary enable row level security;
alter table exercises enable row level security;
alter table user_progress enable row level security;
alter table exercise_attempts enable row level security;
alter table learning_sessions enable row level security;

-- Profiles: users can only see/edit their own profile.
create policy "profiles_select_own" on profiles for select using (auth.uid() = id);
create policy "profiles_update_own" on profiles for update using (auth.uid() = id);
create policy "profiles_insert_own" on profiles for insert with check (auth.uid() = id);

-- Public content (courses, stories, scenes, vocabulary, exercises) is
-- readable by any authenticated user, but never writable from the client.
create policy "courses_read_all" on courses for select using (auth.role() = 'authenticated');
create policy "stories_read_all" on stories for select using (auth.role() = 'authenticated');
create policy "scenes_read_all" on story_scenes for select using (auth.role() = 'authenticated');
create policy "vocabulary_read_all" on vocabulary for select using (auth.role() = 'authenticated');
create policy "exercises_read_all" on exercises for select using (auth.role() = 'authenticated');

-- User-owned data: strict per-user isolation on all operations.
create policy "user_vocab_all_own" on user_vocabulary for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "user_progress_all_own" on user_progress for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "exercise_attempts_all_own" on exercise_attempts for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "learning_sessions_all_own" on learning_sessions for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Note: course/story/scene/vocabulary/exercise content is intended to be
-- managed via the Supabase dashboard, SQL editor, or a service-role admin
-- script — never from the client app, which only ever has the anon key.
-- <<< END migrations/0001_init.sql <<<


-- >>> BEGIN migrations/0002_scenarios.sql >>>
-- =========================================================================
-- FR-01: Scenario Browser
-- Adds the scenario-based learning catalog described in the FR-01 Tech
-- Requirement doc: categories, scenarios (versioned), personas, and
-- per-user scenario progress — plus the backend "API" surface, implemented
-- as SECURITY DEFINER RPC functions rather than a separate REST service,
-- consistent with this project's Supabase-first architecture (see
-- src/lib/supabase.ts and the existing services/*).
--
-- Why RPC functions instead of plain table SELECTs:
--   FR-01 §42 "The API must not trust client-provided premium status" and
--   §43 "The backend must never accept userId from the mobile client as the
--   authoritative identity." Every function below reads auth.uid() from the
--   database session (set by the user's JWT) — it is never passed in as a
--   parameter — and computes `isUnlocked` server-side from the user's
--   subscription state. The client can only ever receive the *result* of
--   that computation, never influence it.
-- =========================================================================

-- =========================================================================
-- ENUMS
-- =========================================================================
create type scenario_level as enum (
  'BEGINNER', 'ELEMENTARY', 'INTERMEDIATE', 'UPPER_INTERMEDIATE', 'ADVANCED'
);
create type scenario_progress_status as enum ('NOT_STARTED', 'IN_PROGRESS', 'COMPLETED');
create type scenario_status as enum ('draft', 'published', 'archived');

-- =========================================================================
-- ENTITLEMENTS
-- FR-01 §42: access must be derived from (user + subscription/entitlement +
-- scenario), never from client state. This is intentionally minimal (a
-- single active-subscription flag) — a real billing integration (Stripe/
-- RevenueCat webhooks writing to this table) is a follow-up, but the shape
-- already supports it: swap the column for a joined `subscriptions` table
-- without touching any RPC signature below.
-- =========================================================================
alter table profiles add column if not exists is_premium_subscriber boolean not null default false;

-- =========================================================================
-- TABLES
-- =========================================================================

-- Categories are backend-driven (FR-01 §14) — the content team can add
-- "Dating", "Indian Weddings", etc. via SQL/admin tooling without a mobile
-- release. Never hard-code category names in the React Native app.
create table categories (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  slug text not null unique,
  icon text,
  display_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- A scenario is a stable, linkable entity; its editable content lives in
-- scenario_versions (FR-01 §27: "Use versioning because published content
-- may change later."). The browser only ever reads the current published
-- version.
create table scenarios (
  id uuid primary key default uuid_generate_v4(),
  slug text not null unique,
  status scenario_status not null default 'draft',
  current_version_id uuid, -- FK added after scenario_versions exists
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table scenario_versions (
  id uuid primary key default uuid_generate_v4(),
  scenario_id uuid not null references scenarios(id) on delete cascade,
  version_number integer not null default 1,
  title text not null,
  description text not null,
  level scenario_level not null,
  duration_minutes integer not null default 5,
  thumbnail_url text,
  is_premium boolean not null default false,
  -- Scenario Detail fields (FR-01 §23) — deliberately just metadata/counts,
  -- never the actual lesson content (video/audio/exercises/transcript):
  -- FR-01 §18 "The Scenario Browser should NOT download complete learning
  -- content." Full interaction/phrase/cultural-note records belong to a
  -- future Scenario Player feature and its own tables.
  objectives text[] not null default '{}',
  interaction_count integer not null default 0,
  phrase_count integer not null default 0,
  cultural_note_count integer not null default 0,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  unique (scenario_id, version_number)
);

alter table scenarios
  add constraint scenarios_current_version_fk
  foreign key (current_version_id) references scenario_versions(id) on delete set null;

-- Many-to-many: a scenario can belong to multiple categories (FR-01 §29).
create table scenario_categories (
  scenario_id uuid not null references scenarios(id) on delete cascade,
  category_id uuid not null references categories(id) on delete cascade,
  primary key (scenario_id, category_id)
);

-- Personas power recommendations (FR-01 §15, §25): e.g. "my partner is
-- Indian", "I travel to India for work", etc., picked during onboarding.
create table personas (
  id uuid primary key default uuid_generate_v4(),
  slug text not null unique,
  name text not null,
  description text,
  created_at timestamptz not null default now()
);

create table scenario_personas (
  scenario_id uuid not null references scenarios(id) on delete cascade,
  persona_id uuid not null references personas(id) on delete cascade,
  relevance integer not null default 1, -- higher = stronger match for that persona
  primary key (scenario_id, persona_id)
);

-- Track which persona(s) a user selected during onboarding — feeds
-- get_recommended_scenarios(). Kept separate from `profiles` so a user can
-- have more than one persona/goal over time.
create table user_personas (
  user_id uuid not null references profiles(id) on delete cascade,
  persona_id uuid not null references personas(id) on delete cascade,
  selected_at timestamptz not null default now(),
  primary key (user_id, persona_id)
);

-- Per-user progress on a scenario (FR-01 §30).
create table user_scenario_progress (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  scenario_id uuid not null references scenarios(id) on delete cascade,
  status scenario_progress_status not null default 'NOT_STARTED',
  completed_interactions integer not null default 0,
  total_interactions integer not null default 0,
  percentage numeric(5, 2) not null default 0,
  last_interaction_id text,
  started_at timestamptz,
  last_accessed_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (user_id, scenario_id)
);

-- =========================================================================
-- INDEXES
-- =========================================================================
create index idx_scenario_versions_scenario on scenario_versions(scenario_id);
create index idx_scenario_versions_published on scenario_versions(scenario_id, published_at desc);
create index idx_scenarios_status on scenarios(status);
create index idx_scenario_categories_category on scenario_categories(category_id);
create index idx_scenario_categories_scenario on scenario_categories(scenario_id);
create index idx_scenario_personas_persona on scenario_personas(persona_id);
create index idx_user_personas_user on user_personas(user_id);
create index idx_user_scenario_progress_user on user_scenario_progress(user_id);
create index idx_user_scenario_progress_scenario on user_scenario_progress(user_id, scenario_id);
-- Full text search across title/description (FR-01 §12 "For V1, search
-- should cover: Scenario title, Scenario description, Category name").
create index idx_scenario_versions_search on scenario_versions
  using gin (to_tsvector('english', title || ' ' || description));

-- =========================================================================
-- ROW LEVEL SECURITY
-- =========================================================================
alter table categories enable row level security;
alter table scenarios enable row level security;
alter table scenario_versions enable row level security;
alter table scenario_categories enable row level security;
alter table personas enable row level security;
alter table scenario_personas enable row level security;
alter table user_personas enable row level security;
alter table user_scenario_progress enable row level security;

-- Content tables: readable by any authenticated user, never writable from
-- the client (same pattern as courses/stories/vocabulary in 0001_init.sql).
-- Note this exposes `is_premium` on scenario_versions — that's intentional
-- and safe (FR-01 §10 State 4 shows the 🔒 badge to everyone); what must
-- never be client-derived is `isUnlocked`, which only the RPC functions
-- below compute, from server-side entitlement state.
create policy "categories_read_all" on categories for select using (auth.role() = 'authenticated' and is_active);
create policy "scenarios_read_all" on scenarios for select using (auth.role() = 'authenticated' and status = 'published');
create policy "scenario_versions_read_all" on scenario_versions for select using (auth.role() = 'authenticated');
create policy "scenario_categories_read_all" on scenario_categories for select using (auth.role() = 'authenticated');
create policy "personas_read_all" on personas for select using (auth.role() = 'authenticated');
create policy "scenario_personas_read_all" on scenario_personas for select using (auth.role() = 'authenticated');

create policy "user_personas_all_own" on user_personas for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "user_scenario_progress_all_own" on user_scenario_progress for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- =========================================================================
-- HELPER: does the current user have an unlocked entitlement for a scenario?
-- Centralizing this means every RPC below applies the exact same rule.
-- =========================================================================
create or replace function public.scenario_is_unlocked(p_is_premium boolean, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when not p_is_premium then true
    when p_user_id is null then false
    else coalesce((select is_premium_subscriber from profiles where id = p_user_id), false)
  end;
$$;

-- =========================================================================
-- API-01 — GET /api/v1/scenario-categories  ==>  get_scenario_categories()
-- =========================================================================
create or replace function public.get_scenario_categories()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'items', coalesce(jsonb_agg(
      jsonb_build_object(
        'id', c.id,
        'name', c.name,
        'slug', c.slug,
        'icon', c.icon,
        'scenarioCount', (
          select count(*) from scenario_categories sc
          join scenarios s on s.id = sc.scenario_id and s.status = 'published'
          where sc.category_id = c.id
        )
      ) order by c.display_order, c.name
    ), '[]'::jsonb)
  )
  from categories c
  where c.is_active;
$$;

-- =========================================================================
-- Shared row -> ScenarioSummary jsonb builder, used by browse/recommended/
-- search so the three endpoints stay byte-for-byte consistent (FR-01 §22
-- "Use the same ScenarioSummary structure as the browse API.").
-- =========================================================================
create or replace function public._scenario_summary_json(
  p_scenario_id uuid,
  p_title text,
  p_slug text,
  p_description text,
  p_thumbnail_url text,
  p_level scenario_level,
  p_duration_minutes integer,
  p_is_premium boolean,
  p_user_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_categories jsonb;
  v_progress jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'slug', c.slug)), '[]'::jsonb)
  into v_categories
  from scenario_categories sc
  join categories c on c.id = sc.category_id
  where sc.scenario_id = p_scenario_id;

  if p_user_id is not null then
    select jsonb_build_object(
      'status', usp.status,
      'completedInteractions', usp.completed_interactions,
      'totalInteractions', usp.total_interactions,
      'percentage', usp.percentage,
      'lastInteractionId', usp.last_interaction_id
    )
    into v_progress
    from user_scenario_progress usp
    where usp.user_id = p_user_id and usp.scenario_id = p_scenario_id;
  end if;

  return jsonb_build_object(
    'id', p_scenario_id,
    'title', p_title,
    'slug', p_slug,
    'description', p_description,
    'thumbnailUrl', p_thumbnail_url,
    'level', p_level,
    'durationMinutes', p_duration_minutes,
    'categories', v_categories,
    'isPremium', p_is_premium,
    'isUnlocked', scenario_is_unlocked(p_is_premium, p_user_id),
    'progress', v_progress
  );
end;
$$;

-- =========================================================================
-- API-02 — GET /api/v1/scenarios  ==>  browse_scenarios(...)
-- =========================================================================
create or replace function public.browse_scenarios(
  p_category text default null,
  p_level scenario_level default null,
  p_max_duration integer default null,
  p_is_premium boolean default null,
  p_page integer default 1,
  p_page_size integer default 20
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_offset integer := greatest(p_page - 1, 0) * greatest(p_page_size, 1);
  v_total integer;
  v_items jsonb;
begin
  with matching as (
    select s.id, sv.title, sv.description, sv.thumbnail_url, sv.level,
           sv.duration_minutes, sv.is_premium, s.slug, sv.published_at
    from scenarios s
    join scenario_versions sv on sv.id = s.current_version_id
    where s.status = 'published'
      and (p_level is null or sv.level = p_level)
      and (p_max_duration is null or sv.duration_minutes <= p_max_duration)
      and (p_is_premium is null or sv.is_premium = p_is_premium)
      and (
        p_category is null or exists (
          select 1 from scenario_categories sc
          join categories c on c.id = sc.category_id
          where sc.scenario_id = s.id and c.slug = p_category
        )
      )
  )
  select count(*) into v_total from matching;

  with matching as (
    select s.id, sv.title, sv.description, sv.thumbnail_url, sv.level,
           sv.duration_minutes, sv.is_premium, s.slug, sv.published_at
    from scenarios s
    join scenario_versions sv on sv.id = s.current_version_id
    where s.status = 'published'
      and (p_level is null or sv.level = p_level)
      and (p_max_duration is null or sv.duration_minutes <= p_max_duration)
      and (p_is_premium is null or sv.is_premium = p_is_premium)
      and (
        p_category is null or exists (
          select 1 from scenario_categories sc
          join categories c on c.id = sc.category_id
          where sc.scenario_id = s.id and c.slug = p_category
        )
      )
    order by published_at desc nulls last
    limit greatest(p_page_size, 1) offset v_offset
  )
  select coalesce(jsonb_agg(
    _scenario_summary_json(id, title, slug, description, thumbnail_url, level, duration_minutes, is_premium, v_user_id)
  ), '[]'::jsonb)
  into v_items
  from matching;

  return jsonb_build_object(
    'items', v_items,
    'pagination', jsonb_build_object(
      'page', p_page,
      'pageSize', p_page_size,
      'totalItems', v_total,
      'hasNextPage', (v_offset + p_page_size) < v_total
    )
  );
end;
$$;

-- =========================================================================
-- API-03 — GET /api/v1/scenarios/recommended  ==>  get_recommended_scenarios(...)
-- Recommendation is explicitly NOT required to be AI-powered in V1
-- (FR-01 §15). This ranks by: persona match > matching the user's stored
-- level > most recently published, then falls back to recency for users
-- with no persona/level yet — always deterministic and explainable.
-- =========================================================================
create or replace function public.get_recommended_scenarios(p_limit integer default 10)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_user_level scenario_level;
  v_items jsonb;
begin
  select case level
    when 'beginner' then 'BEGINNER'::scenario_level
    when 'intermediate' then 'INTERMEDIATE'::scenario_level
    when 'advanced' then 'ADVANCED'::scenario_level
    else null
  end into v_user_level
  from profiles where id = v_user_id;

  with ranked as (
    select
      s.id, sv.title, sv.description, sv.thumbnail_url, sv.level,
      sv.duration_minutes, sv.is_premium, s.slug, sv.published_at,
      coalesce((
        select max(sp.relevance) from scenario_personas sp
        join user_personas up on up.persona_id = sp.persona_id
        where sp.scenario_id = s.id and up.user_id = v_user_id
      ), 0) as persona_score,
      (v_user_level is not null and sv.level = v_user_level) as level_match,
      case
        when v_user_id is not null and (
          select max(sp.relevance) from scenario_personas sp
          join user_personas up on up.persona_id = sp.persona_id
          where sp.scenario_id = s.id and up.user_id = v_user_id
        ) is not null then 'Based on your learning goal'
        when v_user_level is not null and sv.level = v_user_level then 'Matches your level'
        else 'Popular with new learners'
      end as reason
    from scenarios s
    join scenario_versions sv on sv.id = s.current_version_id
    where s.status = 'published'
    order by persona_score desc, level_match desc, sv.published_at desc nulls last
    limit greatest(p_limit, 1)
  )
  select coalesce(jsonb_agg(
    _scenario_summary_json(id, title, slug, description, thumbnail_url, level, duration_minutes, is_premium, v_user_id)
    || jsonb_build_object('reason', reason)
  ), '[]'::jsonb)
  into v_items
  from ranked;

  return jsonb_build_object('items', v_items);
end;
$$;

-- =========================================================================
-- API-04 — GET /api/v1/scenarios/search  ==>  search_scenarios(...)
-- V1 scope (FR-01 §12): title, description, category name only.
-- =========================================================================
create or replace function public.search_scenarios(
  p_query text,
  p_page integer default 1,
  p_page_size integer default 20
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_offset integer := greatest(p_page - 1, 0) * greatest(p_page_size, 1);
  v_total integer;
  v_items jsonb;
  v_like text := '%' || coalesce(trim(p_query), '') || '%';
begin
  with matching as (
    select distinct s.id, sv.title, sv.description, sv.thumbnail_url, sv.level,
           sv.duration_minutes, sv.is_premium, s.slug, sv.published_at
    from scenarios s
    join scenario_versions sv on sv.id = s.current_version_id
    left join scenario_categories sc on sc.scenario_id = s.id
    left join categories c on c.id = sc.category_id
    where s.status = 'published'
      and trim(coalesce(p_query, '')) <> ''
      and (
        sv.title ilike v_like
        or sv.description ilike v_like
        or c.name ilike v_like
      )
  )
  select count(*) into v_total from matching;

  with matching as (
    select distinct s.id, sv.title, sv.description, sv.thumbnail_url, sv.level,
           sv.duration_minutes, sv.is_premium, s.slug, sv.published_at
    from scenarios s
    join scenario_versions sv on sv.id = s.current_version_id
    left join scenario_categories sc on sc.scenario_id = s.id
    left join categories c on c.id = sc.category_id
    where s.status = 'published'
      and trim(coalesce(p_query, '')) <> ''
      and (
        sv.title ilike v_like
        or sv.description ilike v_like
        or c.name ilike v_like
      )
    order by published_at desc nulls last
    limit greatest(p_page_size, 1) offset v_offset
  )
  select coalesce(jsonb_agg(
    _scenario_summary_json(id, title, slug, description, thumbnail_url, level, duration_minutes, is_premium, v_user_id)
  ), '[]'::jsonb)
  into v_items
  from matching;

  return jsonb_build_object(
    'items', v_items,
    'pagination', jsonb_build_object(
      'page', p_page,
      'pageSize', p_page_size,
      'totalItems', v_total,
      'hasNextPage', (v_offset + p_page_size) < v_total
    )
  );
end;
$$;

-- =========================================================================
-- API-05 — GET /api/v1/scenarios/{id}  ==>  get_scenario_detail(...)
-- =========================================================================
create or replace function public.get_scenario_detail(p_scenario_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_row record;
  v_categories jsonb;
  v_progress jsonb;
begin
  select s.id, s.slug, sv.title, sv.description, sv.level, sv.duration_minutes,
         sv.thumbnail_url, sv.is_premium, sv.objectives, sv.interaction_count,
         sv.phrase_count, sv.cultural_note_count
  into v_row
  from scenarios s
  join scenario_versions sv on sv.id = s.current_version_id
  where s.id = p_scenario_id and s.status = 'published';

  if not found then
    return jsonb_build_object('error', jsonb_build_object('code', 'SCENARIO_NOT_FOUND', 'message', 'Scenario not found'));
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'slug', c.slug)), '[]'::jsonb)
  into v_categories
  from scenario_categories sc join categories c on c.id = sc.category_id
  where sc.scenario_id = p_scenario_id;

  if v_user_id is not null then
    select jsonb_build_object(
      'status', usp.status,
      'percentage', usp.percentage,
      'lastInteractionId', usp.last_interaction_id
    )
    into v_progress
    from user_scenario_progress usp
    where usp.user_id = v_user_id and usp.scenario_id = p_scenario_id;
  end if;

  return jsonb_build_object(
    'id', v_row.id,
    'title', v_row.title,
    'slug', v_row.slug,
    'description', v_row.description,
    'level', v_row.level,
    'durationMinutes', v_row.duration_minutes,
    'thumbnailUrl', v_row.thumbnail_url,
    'categories', v_categories,
    'objectives', to_jsonb(v_row.objectives),
    'stats', jsonb_build_object(
      'interactionCount', v_row.interaction_count,
      'phraseCount', v_row.phrase_count,
      'culturalNoteCount', v_row.cultural_note_count
    ),
    'access', jsonb_build_object(
      'isPremium', v_row.is_premium,
      'isUnlocked', scenario_is_unlocked(v_row.is_premium, v_user_id)
    ),
    'progress', v_progress
  );
end;
$$;

-- =========================================================================
-- API-06 — POST /api/v1/scenarios/{id}/start  ==>  start_scenario(...)
-- Requires auth (FR-01 §43) and re-checks access server-side even though
-- the UI should already prevent unauthorized taps (FR-01 §42).
-- =========================================================================
create or replace function public.start_scenario(p_scenario_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_is_premium boolean;
  v_total_interactions integer;
  v_status scenario_status;
  v_progress_status scenario_progress_status;
  v_now timestamptz := now();
  v_resume text;
begin
  if v_user_id is null then
    return jsonb_build_object('error', jsonb_build_object('code', 'NOT_AUTHENTICATED', 'message', 'Sign in required'));
  end if;

  select s.status, sv.is_premium, sv.interaction_count
  into v_status, v_is_premium, v_total_interactions
  from scenarios s join scenario_versions sv on sv.id = s.current_version_id
  where s.id = p_scenario_id;

  if not found or v_status <> 'published' then
    return jsonb_build_object('error', jsonb_build_object('code', 'SCENARIO_NOT_FOUND', 'message', 'Scenario not found'));
  end if;

  if not scenario_is_unlocked(v_is_premium, v_user_id) then
    return jsonb_build_object('error', jsonb_build_object('code', 'NOT_AUTHORIZED', 'message', 'Premium subscription required'));
  end if;

  insert into user_scenario_progress (
    user_id, scenario_id, status, total_interactions, started_at, last_accessed_at
  ) values (
    v_user_id, p_scenario_id, 'IN_PROGRESS'::scenario_progress_status, v_total_interactions, v_now, v_now
  )
  on conflict (user_id, scenario_id) do update
    set status = case
          when user_scenario_progress.status = 'COMPLETED'::scenario_progress_status
            then 'COMPLETED'::scenario_progress_status
          else 'IN_PROGRESS'::scenario_progress_status
        end,
        last_accessed_at = v_now,
        started_at = coalesce(user_scenario_progress.started_at, v_now)
  returning coalesce(last_interaction_id, 'int_001'), status into v_resume, v_progress_status;

  return jsonb_build_object(
    'scenarioId', p_scenario_id,
    'status', v_progress_status,
    'startedAt', v_now,
    'resumeInteractionId', v_resume
  );
end;
$$;

-- =========================================================================
-- Grants: RPCs are callable by any authenticated (or anon, for the public
-- browse/search/category endpoints) client; base tables stay governed by
-- the RLS policies above.
-- =========================================================================
revoke all on function public.scenario_is_unlocked(boolean, uuid) from public, anon, authenticated;
revoke all on function public._scenario_summary_json(uuid, text, text, text, text, scenario_level, integer, boolean, uuid) from public, anon, authenticated;

grant execute on function public.get_scenario_categories() to anon, authenticated;
grant execute on function public.browse_scenarios(text, scenario_level, integer, boolean, integer, integer) to anon, authenticated;
revoke all on function public.get_recommended_scenarios(integer) from public, anon;
grant execute on function public.get_recommended_scenarios(integer) to authenticated;
grant execute on function public.search_scenarios(text, integer, integer) to anon, authenticated;
grant execute on function public.get_scenario_detail(uuid) to anon, authenticated;
revoke all on function public.start_scenario(uuid) from public, anon;
grant execute on function public.start_scenario(uuid) to authenticated;
-- <<< END migrations/0002_scenarios.sql <<<


-- >>> BEGIN migrations/0003_vocabulary_lessons.sql >>>
-- Themed, ordered vocabulary curriculum. Content remains read-only to clients.

create table vocabulary_lessons (
  id uuid primary key default uuid_generate_v4(),
  language text not null,
  title text not null,
  description text not null,
  icon text not null default '📚',
  order_index integer not null check (order_index between 1 and 20),
  created_at timestamptz not null default now(),
  unique (language, order_index)
);

create table vocabulary_lesson_words (
  lesson_id uuid not null references vocabulary_lessons(id) on delete cascade,
  vocabulary_id uuid not null references vocabulary(id) on delete cascade,
  order_index integer not null default 0,
  primary key (lesson_id, vocabulary_id)
);

create table user_vocabulary_lesson_progress (
  user_id uuid not null references profiles(id) on delete cascade,
  lesson_id uuid not null references vocabulary_lessons(id) on delete cascade,
  completed_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create index idx_vocabulary_lessons_language_order on vocabulary_lessons(language, order_index);
create index idx_vocabulary_lesson_words_lesson on vocabulary_lesson_words(lesson_id, order_index);

alter table vocabulary_lessons enable row level security;
alter table vocabulary_lesson_words enable row level security;
alter table user_vocabulary_lesson_progress enable row level security;

create policy "vocabulary_lessons_read_all" on vocabulary_lessons
  for select using (auth.role() = 'authenticated');

create policy "vocabulary_lesson_words_read_all" on vocabulary_lesson_words
  for select using (auth.role() = 'authenticated');

create policy "user_vocabulary_lesson_progress_all_own" on user_vocabulary_lesson_progress
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
-- <<< END migrations/0003_vocabulary_lessons.sql <<<


-- >>> BEGIN migrations/0004_foundations.sql >>>
-- Foundations: core alphabet/pronunciation + essential survival phrases.
-- Content tables are read-only to clients, same pattern as vocabulary_lessons.

create table alphabet_characters (
  id uuid primary key default uuid_generate_v4(),
  language text not null,
  character text not null,
  romanization text,
  pronunciation_guide text not null,
  example_word text,
  example_translation text,
  audio_url text,
  order_index integer not null default 0,
  created_at timestamptz not null default now()
);

create table survival_phrases (
  id uuid primary key default uuid_generate_v4(),
  language text not null,
  category text not null,
  phrase text not null,
  translation text not null,
  pronunciation text,
  audio_url text,
  order_index integer not null default 0,
  created_at timestamptz not null default now()
);

create table user_foundations_progress (
  user_id uuid not null references profiles(id) on delete cascade,
  language text not null,
  alphabet_completed_at timestamptz,
  phrases_completed_at timestamptz,
  primary key (user_id, language)
);

create index idx_alphabet_characters_language_order on alphabet_characters(language, order_index);
create index idx_survival_phrases_language_category_order on survival_phrases(language, category, order_index);

alter table alphabet_characters enable row level security;
alter table survival_phrases enable row level security;
alter table user_foundations_progress enable row level security;

create policy "alphabet_characters_read_all" on alphabet_characters
  for select using (auth.role() = 'authenticated');

create policy "survival_phrases_read_all" on survival_phrases
  for select using (auth.role() = 'authenticated');

create policy "user_foundations_progress_all_own" on user_foundations_progress
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
-- <<< END migrations/0004_foundations.sql <<<


-- >>> BEGIN migrations/0005_grants_and_hardening.sql >>>
-- Syncs hardened SECURITY DEFINER function execute privileges and explicit
-- table/column grants for Supabase's Data API (anon/authenticated/service_role).

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.scenario_is_unlocked(boolean, uuid) from public, anon, authenticated;
revoke all on function public._scenario_summary_json(uuid, text, text, text, text, scenario_level, integer, boolean, uuid) from public, anon, authenticated;

revoke all on function public.get_recommended_scenarios(integer) from public, anon;
grant execute on function public.get_recommended_scenarios(integer) to authenticated;

revoke all on function public.start_scenario(uuid) from public, anon;
grant execute on function public.start_scenario(uuid) to authenticated;

grant usage on schema public to anon, authenticated, service_role;

grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;

grant select on
  public.courses,
  public.stories,
  public.story_scenes,
  public.vocabulary,
  public.exercises,
  public.categories,
  public.scenarios,
  public.scenario_versions,
  public.scenario_categories,
  public.personas,
  public.scenario_personas,
  public.vocabulary_lessons,
  public.vocabulary_lesson_words,
  public.alphabet_characters,
  public.survival_phrases
to authenticated;

grant select on public.profiles to authenticated;
grant insert (
  id, email, display_name, avatar_url, native_language, learning_language,
  level, daily_goal_minutes, streak_count, last_activity_date, onboarding_completed
) on public.profiles to authenticated;
grant update (
  email, display_name, avatar_url, native_language, learning_language,
  level, daily_goal_minutes, streak_count, last_activity_date, onboarding_completed
) on public.profiles to authenticated;

grant select, insert, update, delete on
  public.user_vocabulary,
  public.user_progress,
  public.exercise_attempts,
  public.learning_sessions,
  public.user_personas,
  public.user_scenario_progress,
  public.user_vocabulary_lesson_progress,
  public.user_foundations_progress
to authenticated;
-- <<< END migrations/0005_grants_and_hardening.sql <<<


-- >>> BEGIN seed.sql >>>
-- LingoScenes seed data — ORIGINAL sample content for a German course.
-- Audio/video URLs point at placeholder paths in a `media` Supabase Storage
-- bucket (public). Replace them with real uploaded files at those paths, or
-- swap in URLs from a TTS provider — see README "Adding your own content".
--
-- Run after 0001_init.sql: `supabase db execute -f supabase/seed.sql`
-- or paste into the Supabase SQL editor.

-- =========================================================================
-- COURSES
-- =========================================================================
insert into courses (id, name, language, description, level) values
  ('c0000000-0000-0000-0000-000000000001', 'German Starter Path', 'de', 'Everyday scenes for absolute beginners.', 'beginner'),
  ('c0000000-0000-0000-0000-000000000002', 'German Everyday Life', 'de', 'Conversations for getting around daily life.', 'intermediate'),
  ('c0000000-0000-0000-0000-000000000003', 'German in Depth', 'de', 'Nuanced, longer-form dialogues for confident speakers.', 'advanced');

-- =========================================================================
-- STORIES (10 total: 5 beginner, 3 intermediate, 2 advanced)
-- =========================================================================
insert into stories (id, course_id, title, description, difficulty, topic, thumbnail_url, duration_minutes, order_index) values
  ('50000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'Coffee at the Corner Café', 'Order a coffee and make small talk with the barista.', 'beginner', 'food', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/cafe.jpg', 4, 1),
  ('50000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001', 'Meeting a New Neighbor', 'Introduce yourself to someone who just moved in.', 'beginner', 'social', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/neighbor.jpg', 4, 2),
  ('50000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000001', 'Finding the Train Platform', 'Ask for directions at a busy train station.', 'beginner', 'travel', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/train.jpg', 5, 3),
  ('50000000-0000-0000-0000-000000000004', 'c0000000-0000-0000-0000-000000000001', 'Grocery Shopping Basics', 'Buy fruit, bread, and cheese at the market.', 'beginner', 'food', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/market.jpg', 5, 4),
  ('50000000-0000-0000-0000-000000000005', 'c0000000-0000-0000-0000-000000000001', 'A Rainy Day Plan', 'Two friends decide what to do when it starts raining.', 'beginner', 'social', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/rain.jpg', 4, 5),
  ('50000000-0000-0000-0000-000000000006', 'c0000000-0000-0000-0000-000000000002', 'Booking a Doctor''s Appointment', 'Call a clinic to schedule a check-up.', 'intermediate', 'health', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/doctor.jpg', 6, 1),
  ('50000000-0000-0000-0000-000000000007', 'c0000000-0000-0000-0000-000000000002', 'Apartment Hunting', 'Discuss a flat viewing with a landlord.', 'intermediate', 'housing', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/apartment.jpg', 7, 2),
  ('50000000-0000-0000-0000-000000000008', 'c0000000-0000-0000-0000-000000000002', 'A Job Interview', 'Answer common interview questions with confidence.', 'intermediate', 'work', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/interview.jpg', 7, 3),
  ('50000000-0000-0000-0000-000000000009', 'c0000000-0000-0000-0000-000000000003', 'A Disagreement at Dinner', 'Two old friends debate politics over dinner.', 'advanced', 'social', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/dinner.jpg', 8, 1),
  ('50000000-0000-0000-0000-000000000010', 'c0000000-0000-0000-0000-000000000003', 'Negotiating a Contract', 'A freelancer negotiates project terms with a client.', 'advanced', 'work', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/thumbnails/contract.jpg', 9, 2);

-- =========================================================================
-- STORY SCENES (3 scenes for the first story shown in full detail;
-- remaining stories get 2-3 lighter scenes each to keep seed data manageable)
-- =========================================================================

-- Story 1: Coffee at the Corner Café
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0001-000000000001', '50000000-0000-0000-0000-000000000001', 1, 'Barista', 'Guten Morgen! Was möchten Sie trinken?', 'Good morning! What would you like to drink?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/cafe_1.mp3'),
  ('a0000000-0000-0000-0001-000000000002', '50000000-0000-0000-0000-000000000001', 2, 'Anna', 'Ich hätte gern einen Kaffee mit Milch, bitte.', 'I would like a coffee with milk, please.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/cafe_2.mp3'),
  ('a0000000-0000-0000-0001-000000000003', '50000000-0000-0000-0000-000000000001', 3, 'Barista', 'Kommt sofort! Das macht drei Euro fünfzig.', 'Coming right up! That will be three euros fifty.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/cafe_3.mp3');

-- Story 2: Meeting a New Neighbor
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0002-000000000001', '50000000-0000-0000-0000-000000000002', 1, 'Tom', 'Hallo! Ich bin Tom. Ich wohne nebenan.', 'Hello! I''m Tom. I live next door.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/neighbor_1.mp3'),
  ('a0000000-0000-0000-0002-000000000002', '50000000-0000-0000-0000-000000000002', 2, 'Lena', 'Schön, dich kennenzulernen! Ich heiße Lena.', 'Nice to meet you! My name is Lena.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/neighbor_2.mp3');

-- Story 3: Finding the Train Platform
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0003-000000000001', '50000000-0000-0000-0000-000000000003', 1, 'Reisender', 'Entschuldigung, wo ist Gleis fünf?', 'Excuse me, where is platform five?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/train_1.mp3'),
  ('a0000000-0000-0000-0003-000000000002', '50000000-0000-0000-0000-000000000003', 2, 'Angestellte', 'Gehen Sie geradeaus und dann links.', 'Go straight ahead and then left.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/train_2.mp3');

-- Story 4: Grocery Shopping Basics
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0004-000000000001', '50000000-0000-0000-0000-000000000004', 1, 'Verkäufer', 'Guten Tag! Brauchen Sie Hilfe?', 'Good day! Do you need help?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/market_1.mp3'),
  ('a0000000-0000-0000-0004-000000000002', '50000000-0000-0000-0000-000000000004', 2, 'Kunde', 'Ja, ich suche frisches Brot und Käse.', 'Yes, I''m looking for fresh bread and cheese.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/market_2.mp3');

-- Story 5: A Rainy Day Plan
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0005-000000000001', '50000000-0000-0000-0000-000000000005', 1, 'Mia', 'Es regnet! Was machen wir jetzt?', 'It''s raining! What do we do now?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/rain_1.mp3'),
  ('a0000000-0000-0000-0005-000000000002', '50000000-0000-0000-0000-000000000005', 2, 'Jonas', 'Lass uns einen Film zu Hause schauen.', 'Let''s watch a movie at home.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/rain_2.mp3');

-- Story 6: Booking a Doctor's Appointment
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0006-000000000001', '50000000-0000-0000-0000-000000000006', 1, 'Empfang', 'Praxis Dr. Weber, wie kann ich helfen?', 'Dr. Weber''s office, how can I help?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/doctor_1.mp3'),
  ('a0000000-0000-0000-0006-000000000002', '50000000-0000-0000-0000-000000000006', 2, 'Patient', 'Ich möchte einen Termin vereinbaren.', 'I would like to schedule an appointment.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/doctor_2.mp3');

-- Story 7: Apartment Hunting
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0007-000000000001', '50000000-0000-0000-0000-000000000007', 1, 'Vermieter', 'Die Wohnung hat zwei Zimmer und einen Balkon.', 'The apartment has two rooms and a balcony.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/apartment_1.mp3'),
  ('a0000000-0000-0000-0007-000000000002', '50000000-0000-0000-0000-000000000007', 2, 'Mieterin', 'Wie hoch ist die Miete pro Monat?', 'How much is the rent per month?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/apartment_2.mp3');

-- Story 8: A Job Interview
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0008-000000000001', '50000000-0000-0000-0000-000000000008', 1, 'Personaler', 'Warum möchten Sie bei uns arbeiten?', 'Why do you want to work with us?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/interview_1.mp3'),
  ('a0000000-0000-0000-0008-000000000002', '50000000-0000-0000-0000-000000000008', 2, 'Bewerberin', 'Ich schätze die Unternehmenskultur sehr.', 'I value the company culture a lot.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/interview_2.mp3');

-- Story 9: A Disagreement at Dinner
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0009-000000000001', '50000000-0000-0000-0000-000000000009', 1, 'Karl', 'Ich bin anderer Meinung als du.', 'I have a different opinion than you.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/dinner_1.mp3'),
  ('a0000000-0000-0000-0009-000000000002', '50000000-0000-0000-0000-000000000009', 2, 'Petra', 'Lass es uns in Ruhe diskutieren.', 'Let''s discuss it calmly.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/dinner_2.mp3');

-- Story 10: Negotiating a Contract
insert into story_scenes (id, story_id, order_index, character, dialogue, translation, audio_url) values
  ('a0000000-0000-0000-0010-000000000001', '50000000-0000-0000-0000-000000000010', 1, 'Klient', 'Können wir über die Bedingungen sprechen?', 'Can we talk about the terms?', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/contract_1.mp3'),
  ('a0000000-0000-0000-0010-000000000002', '50000000-0000-0000-0000-000000000010', 2, 'Freelancer', 'Natürlich, ich schlage eine Anzahlung vor.', 'Of course, I suggest a deposit.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/contract_2.mp3');

-- =========================================================================
-- VOCABULARY (a bank of words used across the above scenes)
-- =========================================================================
insert into vocabulary (id, word, translation, pronunciation, part_of_speech, example_sentence, audio_url, language) values
  ('b0000000-0000-0000-0000-000000000001', 'Kaffee', 'coffee', 'KAH-fay', 'noun', 'Ich trinke gern Kaffee am Morgen.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_kaffee.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000002', 'Milch', 'milk', 'milkh', 'noun', 'Die Milch ist im Kühlschrank.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_milch.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000003', 'nebenan', 'next door', 'NAY-ben-an', 'adverb', 'Meine Freundin wohnt nebenan.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_nebenan.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000004', 'Gleis', 'platform (train)', 'glyce', 'noun', 'Der Zug fährt von Gleis drei ab.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_gleis.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000005', 'Brot', 'bread', 'broht', 'noun', 'Ich kaufe frisches Brot jeden Tag.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_brot.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000006', 'Termin', 'appointment', 'ter-MEEN', 'noun', 'Ich habe morgen einen Termin.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_termin.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000007', 'Miete', 'rent', 'MEE-teh', 'noun', 'Die Miete ist diesen Monat gestiegen.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_miete.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000008', 'Unternehmenskultur', 'company culture', 'oon-ter-NAY-mens-kool-toor', 'noun', 'Die Unternehmenskultur gefällt mir gut.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_kultur.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000009', 'Meinung', 'opinion', 'MY-noong', 'noun', 'Das ist nur meine Meinung.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_meinung.mp3', 'de'),
  ('b0000000-0000-0000-0000-000000000010', 'Anzahlung', 'deposit', 'AHN-tsah-loong', 'noun', 'Ich zahle eine Anzahlung von zehn Prozent.', 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/word_anzahlung.mp3', 'de');

-- =========================================================================
-- EXERCISES (mixed types, tied to stories/scenes)
-- =========================================================================

-- Story 1 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0001-000000000001', 'multiple_choice', 'What does "Guten Morgen" mean?', 'Good morning', array['Good morning','Good night','Good afternoon','Goodbye'], '"Morgen" means morning in German.', null, 1),
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0001-000000000002', 'fill_blank', 'Ich hätte gern einen ___ mit Milch.', 'Kaffee', null, '"Kaffee" is the German word for coffee.', null, 2),
  ('50000000-0000-0000-0000-000000000001', null, 'word_order', 'Build the sentence: "That will be three euros fifty."', 'Das macht drei Euro fünfzig', array['Das','macht','drei','Euro','fünfzig'], null, null, 3),
  ('50000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0001-000000000002', 'listening', 'Listen and select what Anna orders.', 'Kaffee mit Milch', array['Kaffee mit Milch','Tee mit Zucker','Kaffee schwarz','Heiße Schokolade'], null, 'https://YOUR_PROJECT.supabase.co/storage/v1/object/public/media/audio/cafe_2.mp3', 4);

-- Story 2 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000002', null, 'vocabulary', 'What does "nebenan" mean?', 'next door', array['next door','far away','upstairs','downtown'], null, null, 1),
  ('50000000-0000-0000-0000-000000000002', null, 'translation', 'Translate: "Nice to meet you!"', 'Schön, dich kennenzulernen', null, 'This is a common informal greeting when meeting someone new.', null, 2);

-- Story 3 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000003', null, 'multiple_choice', 'What does "Gleis" mean?', 'Platform', array['Platform','Ticket','Train','Station'], null, null, 1),
  ('50000000-0000-0000-0000-000000000003', null, 'fill_blank', 'Entschuldigung, wo ist ___ fünf?', 'Gleis', null, null, null, 2);

-- Story 4 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000004', null, 'vocabulary', 'What does "Brot" mean?', 'bread', array['bread','cheese','butter','milk'], null, null, 1),
  ('50000000-0000-0000-0000-000000000004', null, 'word_order', 'Build: "I''m looking for fresh bread and cheese."', 'Ich suche frisches Brot und Käse', array['Ich','suche','frisches','Brot','und','Käse'], null, null, 2);

-- Story 5 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000005', null, 'translation', 'Translate: "It''s raining!"', 'Es regnet', null, null, null, 1);

-- Story 6 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000006', null, 'vocabulary', 'What does "Termin" mean?', 'appointment', array['appointment','doctor','medicine','waiting room'], null, null, 1),
  ('50000000-0000-0000-0000-000000000006', null, 'fill_blank', 'Ich möchte einen ___ vereinbaren.', 'Termin', null, null, null, 2);

-- Story 7 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000007', null, 'vocabulary', 'What does "Miete" mean?', 'rent', array['rent','apartment','balcony','landlord'], null, null, 1),
  ('50000000-0000-0000-0000-000000000007', null, 'translation', 'Translate: "How much is the rent per month?"', 'Wie hoch ist die Miete pro Monat', null, null, null, 2);

-- Story 8 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000008', null, 'multiple_choice', 'What does "Unternehmenskultur" mean?', 'Company culture', array['Company culture','Job interview','Salary','Office building'], null, null, 1);

-- Story 9 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000009', null, 'vocabulary', 'What does "Meinung" mean?', 'opinion', array['opinion','fact','argument','question'], null, null, 1),
  ('50000000-0000-0000-0000-000000000009', null, 'translation', 'Translate: "Let''s discuss it calmly."', 'Lass es uns in Ruhe diskutieren', null, null, null, 2);

-- Story 10 exercises
insert into exercises (story_id, scene_id, type, question, answer, options, explanation, audio_url, order_index) values
  ('50000000-0000-0000-0000-000000000010', null, 'vocabulary', 'What does "Anzahlung" mean?', 'deposit', array['deposit','invoice','contract','refund'], null, null, 1),
  ('50000000-0000-0000-0000-000000000010', null, 'word_order', 'Build: "Of course, I suggest a deposit."', 'Natürlich ich schlage eine Anzahlung vor', array['Natürlich','ich','schlage','eine','Anzahlung','vor'], null, null, 2);
-- <<< END seed.sql <<<


-- >>> BEGIN seed_scenarios.sql >>>
-- Seed data for FR-01 Scenario Browser.
-- Run after 0002_scenarios.sql (and after 0001_init.sql/seed.sql).
-- Mirrors the exact example scenarios/categories from the Tech Requirement
-- doc (§1.1 Business Objective, §13 Filtering, §15 Recommended Scenarios).

-- =========================================================================
-- CATEGORIES
-- =========================================================================
insert into categories (id, name, slug, icon, display_order) values
  ('c0000000-0000-0000-0000-000000000001', 'Relationships', 'relationships', 'heart', 1),
  ('c0000000-0000-0000-0000-000000000002', 'Travel', 'travel', 'plane', 2),
  ('c0000000-0000-0000-0000-000000000003', 'Family', 'family', 'home', 3),
  ('c0000000-0000-0000-0000-000000000004', 'Work', 'work', 'briefcase', 4),
  ('c0000000-0000-0000-0000-000000000005', 'Everyday', 'everyday', 'sun', 5),
  ('c0000000-0000-0000-0000-000000000006', 'Culture', 'culture', 'globe', 6);

-- =========================================================================
-- PERSONAS (selected during onboarding; feed get_recommended_scenarios)
-- =========================================================================
insert into personas (id, slug, name, description) values
  ('d0000000-0000-0000-0000-000000000001', 'partner-is-indian', 'My partner is Indian', 'Learning Hindi to connect with a partner and their family'),
  ('d0000000-0000-0000-0000-000000000002', 'travel-to-india', 'Traveling to India', 'Learning Hindi for an upcoming trip'),
  ('d0000000-0000-0000-0000-000000000003', 'work-with-india', 'Working with Indian colleagues', 'Learning Hindi for office/work contexts'),
  ('d0000000-0000-0000-0000-000000000004', 'general-interest', 'General interest', 'Learning Hindi for culture and general enrichment');

-- =========================================================================
-- SCENARIOS + their current published version
-- (Thumbnails point at a placeholder CDN path; see README for how to swap
-- in real Supabase Storage URLs — same pattern as supabase/seed.sql.)
-- =========================================================================
do $$
declare
  v_scenario_id uuid;
  v_version_id uuid;
begin
  -- 1. Meeting Your Partner's Parents
  v_scenario_id := 'e0000000-0000-0000-0000-000000000001';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'meeting-your-partners-parents', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Meeting Your Partner''s Parents',
    'Learn how to greet and talk to your partner''s parents.', 'BEGINNER', 8,
    'https://cdn.example.com/scn_meeting_partners_parents.jpg', false,
    array['Greet older people respectfully', 'Introduce yourself', 'Answer basic questions', 'Accept an offer of tea'],
    8, 12, 3, now() - interval '30 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000001'), (v_scenario_id, 'c0000000-0000-0000-0000-000000000003');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000001', 10);

  -- 2. Ordering Food
  v_scenario_id := 'e0000000-0000-0000-0000-000000000002';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'ordering-food', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Ordering Food',
    'Learn how to order food naturally in Hindi.', 'BEGINNER', 6,
    'https://cdn.example.com/scn_ordering_food.jpg', false,
    array['Order a dish confidently', 'Ask for the bill', 'Ask about spice level', 'Say thank you'],
    6, 10, 2, now() - interval '28 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000002'), (v_scenario_id, 'c0000000-0000-0000-0000-000000000005');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000002', 8);

  -- 3. Talking to Grandparents
  v_scenario_id := 'e0000000-0000-0000-0000-000000000003';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'talking-to-grandparents', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Talking to Grandparents',
    'Warm, respectful conversation starters for elders in the family.', 'ELEMENTARY', 7,
    'https://cdn.example.com/scn_grandparents.jpg', true,
    array['Use respectful pronouns', 'Ask about their day', 'Share a family update', 'Say goodbye warmly'],
    7, 11, 4, now() - interval '25 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000003');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000001', 6);

  -- 4. Taking an Auto-Rickshaw
  v_scenario_id := 'e0000000-0000-0000-0000-000000000004';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'taking-an-auto-rickshaw', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Taking an Auto-Rickshaw',
    'Negotiate a fare and give directions to an auto-rickshaw driver.', 'BEGINNER', 5,
    'https://cdn.example.com/scn_auto_rickshaw.jpg', false,
    array['Ask if the driver is available', 'Negotiate or confirm a fare', 'Give a destination', 'Ask to stop'],
    5, 9, 2, now() - interval '20 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000002'), (v_scenario_id, 'c0000000-0000-0000-0000-000000000005');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000002', 9);

  -- 5. Introducing Yourself
  v_scenario_id := 'e0000000-0000-0000-0000-000000000005';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'introducing-yourself', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Introducing Yourself',
    'The essential first-conversation phrases every beginner needs.', 'BEGINNER', 4,
    'https://cdn.example.com/scn_introducing_yourself.jpg', false,
    array['Say your name', 'Say where you''re from', 'Ask someone''s name', 'Exchange a friendly greeting'],
    4, 8, 1, now() - interval '35 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000005');
  insert into scenario_personas (scenario_id, persona_id, relevance) values
    (v_scenario_id, 'd0000000-0000-0000-0000-000000000004', 10),
    (v_scenario_id, 'd0000000-0000-0000-0000-000000000002', 5);

  -- 6. Office Small Talk
  v_scenario_id := 'e0000000-0000-0000-0000-000000000006';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'office-small-talk', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Office Small Talk',
    'Casual, friendly conversation with Hindi-speaking colleagues.', 'INTERMEDIATE', 9,
    'https://cdn.example.com/scn_office_small_talk.jpg', true,
    array['Make weekend small talk', 'Talk about the weather', 'Offer to get chai', 'Wrap up a conversation politely'],
    9, 14, 2, now() - interval '15 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000004');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000003', 10);

  -- 7. Shopping
  v_scenario_id := 'e0000000-0000-0000-0000-000000000007';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'shopping', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Shopping',
    'Ask for sizes, prices, and haggle politely at a local market.', 'ELEMENTARY', 7,
    'https://cdn.example.com/scn_shopping.jpg', false,
    array['Ask the price', 'Ask for a different size/color', 'Negotiate a discount', 'Complete the purchase'],
    7, 12, 3, now() - interval '18 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000002'), (v_scenario_id, 'c0000000-0000-0000-0000-000000000005');

  -- 8. Talking to a Doctor
  v_scenario_id := 'e0000000-0000-0000-0000-000000000008';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'talking-to-a-doctor', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Talking to a Doctor',
    'Describe symptoms and understand basic medical advice.', 'UPPER_INTERMEDIATE', 10,
    'https://cdn.example.com/scn_doctor.jpg', true,
    array['Describe a symptom', 'Answer yes/no health questions', 'Understand simple instructions', 'Ask about medication'],
    10, 16, 2, now() - interval '10 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000005');

  -- 9. Attending an Indian Wedding
  v_scenario_id := 'e0000000-0000-0000-0000-000000000009';
  insert into scenarios (id, slug, status) values (v_scenario_id, 'attending-an-indian-wedding', 'published');
  insert into scenario_versions (id, scenario_id, version_number, title, description, level, duration_minutes, thumbnail_url, is_premium, objectives, interaction_count, phrase_count, cultural_note_count, published_at)
  values (uuid_generate_v4(), v_scenario_id, 1, 'Attending an Indian Wedding',
    'Navigate greetings, blessings, and celebrations at a Hindi wedding.', 'ADVANCED', 12,
    'https://cdn.example.com/scn_indian_wedding.jpg', true,
    array['Offer congratulations', 'Understand ceremony vocabulary', 'Compliment the celebration', 'Take a respectful leave'],
    12, 20, 6, now() - interval '5 days')
  returning id into v_version_id;
  update scenarios set current_version_id = v_version_id where id = v_scenario_id;
  insert into scenario_categories (scenario_id, category_id) values (v_scenario_id, 'c0000000-0000-0000-0000-000000000001'), (v_scenario_id, 'c0000000-0000-0000-0000-000000000006');
  insert into scenario_personas (scenario_id, persona_id, relevance) values (v_scenario_id, 'd0000000-0000-0000-0000-000000000001', 9);
end $$;
-- <<< END seed_scenarios.sql <<<


-- >>> BEGIN seed_vocabulary_lessons.sql >>>
-- Run after seed.sql and migrations/0003_vocabulary_lessons.sql.
-- Add words to each lesson through vocabulary_lesson_words as the curriculum grows.

insert into vocabulary_lessons (language, title, description, icon, order_index) values
  ('de', 'Greetings', 'Say hello, goodbye, and make a friendly first impression.', '👋', 1),
  ('de', 'People & Family', 'Talk about the people closest to you.', '👨‍👩‍👧', 2),
  ('de', 'Numbers & Time', 'Use numbers, days, and everyday time expressions.', '🕒', 3),
  ('de', 'Food & Drinks', 'Order and talk about food and drinks.', '☕', 4),
  ('de', 'Home', 'Name rooms, objects, and places around the home.', '🏠', 5),
  ('de', 'Getting Around', 'Navigate transport, directions, and stations.', '🚆', 6),
  ('de', 'At the Shops', 'Buy everyday items and ask about prices.', '🛍️', 7),
  ('de', 'Weather & Nature', 'Describe the weather and the world outside.', '🌦️', 8),
  ('de', 'Health', 'Handle appointments and basic health needs.', '🩺', 9),
  ('de', 'Daily Routine', 'Describe what you do throughout the day.', '🌅', 10),
  ('de', 'Work & Study', 'Use practical vocabulary for work and study.', '💼', 11),
  ('de', 'Feelings & Opinions', 'Express feelings, preferences, and opinions.', '💬', 12),
  ('de', 'Leisure & Hobbies', 'Talk about how you spend your free time.', '⚽', 13),
  ('de', 'Communication', 'Connect, ask questions, and keep a conversation going.', '💭', 14),
  ('de', 'Travel & Hotels', 'Manage common travel and accommodation situations.', '🧳', 15),
  ('de', 'City Life', 'Find your way around town and local services.', '🏙️', 16),
  ('de', 'Clothes & Shopping', 'Describe clothing, sizes, and purchases.', '👕', 17),
  ('de', 'Technology', 'Use essential words for devices and the internet.', '💻', 18),
  ('de', 'Plans & Invitations', 'Make plans and invite people to join you.', '📅', 19),
  ('de', 'Review & Real Life', 'Bring your new vocabulary into everyday conversations.', '🌟', 20)
on conflict (language, order_index) do update
  set title = excluded.title,
      description = excluded.description,
      icon = excluded.icon;

insert into vocabulary_lesson_words (lesson_id, vocabulary_id, order_index)
select lesson.id, word.id, assignments.order_index
from (
  values
    (4, 'Kaffee', 1), (4, 'Milch', 2), (4, 'Brot', 3),
    (6, 'Gleis', 1), (9, 'Termin', 1), (11, 'Unternehmenskultur', 1),
    (12, 'Meinung', 1), (16, 'nebenan', 1), (16, 'Miete', 2),
    (20, 'Anzahlung', 1)
) as assignments(lesson_order, word_value, order_index)
join vocabulary_lessons lesson
  on lesson.language = 'de' and lesson.order_index = assignments.lesson_order
join vocabulary word
  on word.language = 'de' and word.word = assignments.word_value
on conflict (lesson_id, vocabulary_id) do update
  set order_index = excluded.order_index;
-- <<< END seed_vocabulary_lessons.sql <<<


-- >>> BEGIN seed_foundations.sql >>>
-- Run after migrations/0004_foundations.sql.
-- Latin-script languages (de, es, fr) get a "pronunciation guide" (sounds/spelling
-- rules that trip up new learners) since they don't have a separate alphabet to teach.
-- Script-based languages (hi, ja) get their actual core characters.

-- ===== Alphabet / pronunciation =====

insert into alphabet_characters (language, character, romanization, pronunciation_guide, example_word, example_translation, order_index) values
-- German
('de', 'ä', 'ae', 'Like "e" in "bed", fronted', 'Männer', 'men', 1),
('de', 'ö', 'oe', 'Like French "eu", round your lips saying "e"', 'schön', 'beautiful', 2),
('de', 'ü', 'ue', 'Like French "u", say "ee" with rounded lips', 'für', 'for', 3),
('de', 'ß', 'ss', 'Sharp "s" sound, never voiced like "z"', 'Straße', 'street', 4),
('de', 'ei', 'ai', 'Like "eye"', 'nein', 'no', 5),
('de', 'ie', 'ee', 'Long "ee" sound', 'sie', 'she/they', 6),
('de', 'sch', 'sh', 'Like English "sh"', 'schnell', 'fast', 7),
('de', 'ch', 'kh', 'Soft rasp at the back of the throat (after a,o,u) or front (after i,e)', 'ich', 'I', 8),
('de', 'w', 'v', 'Always pronounced like English "v"', 'wir', 'we', 9),
('de', 'z', 'ts', 'Always pronounced like "ts"', 'Zeit', 'time', 10),
-- Spanish
('es', 'a e i o u', '', 'Vowels are always short and pure — never diphthongized', 'casa', 'house', 1),
('es', 'll', 'y', 'Like English "y" in "yes" (varies by region)', 'llamar', 'to call', 2),
('es', 'ñ', 'ny', 'Like "ny" in "canyon"', 'año', 'year', 3),
('es', 'rr', 'rr', 'Strongly rolled/trilled r', 'perro', 'dog', 4),
('es', 'j', 'h', 'Harsh "h" sound from the throat', 'trabajo', 'work', 5),
('es', 'h', '', 'Always silent', 'hola', 'hello', 6),
('es', 'c (+e/i)', 'th/s', 'Soft "th" in Spain, "s" in Latin America', 'cielo', 'sky', 7),
('es', 'z', 'th/s', 'Soft "th" in Spain, "s" in Latin America', 'zapato', 'shoe', 8),
('es', 'v', 'b', 'Pronounced like a soft "b", not English "v"', 'vino', 'wine', 9),
('es', 'que/qui', 'ke/ki', '"u" is silent — hard "k" sound', 'queso', 'cheese', 10),
-- French
('fr', 'an/en', 'ah(n)', 'Nasal vowel — air through the nose, no hard "n"', 'enfant', 'child', 1),
('fr', 'in/un', 'a(n)', 'Nasal vowel, like "an" said through the nose', 'vin', 'wine', 2),
('fr', 'on', 'oh(n)', 'Nasal vowel — round lips, no hard "n"', 'bonjour', 'hello', 3),
('fr', 'u', 'ü', 'Say "ee" with rounded lips (different from "ou")', 'tu', 'you', 4),
('fr', 'ou', 'oo', 'Like English "oo" in "moon"', 'vous', 'you (formal)', 5),
('fr', 'r', '', 'Guttural, from the back of the throat', 'merci', 'thank you', 6),
('fr', 'é', 'ay', 'Closed "e", like "ay" without the glide', 'café', 'coffee', 7),
('fr', 'è/ê', 'eh', 'Open "e", like "e" in "bed"', 'très', 'very', 8),
('fr', 'ç', 's', 'Always a soft "s" sound', 'français', 'French', 9),
('fr', 'gn', 'ny', 'Like "ny" in "canyon"', 'montagne', 'mountain', 10),
-- Hindi (Devanagari core vowels + consonants)
('hi', 'अ', 'a', 'Short "a" as in "about"', 'अनार', 'pomegranate', 1),
('hi', 'आ', 'aa', 'Long "aa" as in "father"', 'आम', 'mango', 2),
('hi', 'इ', 'i', 'Short "i" as in "sit"', 'इमली', 'tamarind', 3),
('hi', 'ई', 'ee', 'Long "ee" as in "see"', 'ईख', 'sugarcane', 4),
('hi', 'उ', 'u', 'Short "u" as in "put"', 'उल्लू', 'owl', 5),
('hi', 'ऊ', 'oo', 'Long "oo" as in "food"', 'ऊन', 'wool', 6),
('hi', 'ए', 'e', 'Like "ay" in "say"', 'एक', 'one', 7),
('hi', 'ओ', 'o', 'Like "o" in "go"', 'ओस', 'dew', 8),
('hi', 'क', 'ka', 'Unaspirated "k"', 'कमल', 'lotus', 9),
('hi', 'ख', 'kha', 'Aspirated "k" — with a puff of breath', 'खरगोश', 'rabbit', 10),
('hi', 'ग', 'ga', 'Hard "g" as in "go"', 'गाय', 'cow', 11),
('hi', 'च', 'cha', 'Like "ch" in "chair"', 'चाय', 'tea', 12),
('hi', 'त', 'ta', 'Dental "t" — tongue touches teeth', 'तारा', 'star', 13),
('hi', 'न', 'na', 'Like English "n"', 'नमक', 'salt', 14),
('hi', 'म', 'ma', 'Like English "m"', 'मछली', 'fish', 15),
-- Japanese (hiragana, gojūon a-line through k/s-line)
('ja', 'あ', 'a', 'Short "a" as in "father"', 'あさ', 'morning', 1),
('ja', 'い', 'i', 'Short "i" as in "see"', 'いぬ', 'dog', 2),
('ja', 'う', 'u', 'Short "u", lips not rounded', 'うみ', 'sea', 3),
('ja', 'え', 'e', 'Like "e" in "bed"', 'えき', 'station', 4),
('ja', 'お', 'o', 'Like "o" in "go"', 'おちゃ', 'tea', 5),
('ja', 'か', 'ka', 'Like "ka" in "car"', 'かさ', 'umbrella', 6),
('ja', 'き', 'ki', 'Like "key"', 'きた', 'north', 7),
('ja', 'く', 'ku', 'Like "coo" (unrounded)', 'くも', 'cloud/spider', 8),
('ja', 'さ', 'sa', 'Like "sa" in "sun"', 'さかな', 'fish', 9),
('ja', 'し', 'shi', 'Like "she"', 'しお', 'salt', 10),
('ja', 'す', 'su', 'Like "su" (unrounded)', 'すし', 'sushi', 11),
('ja', 'そ', 'so', 'Like "so"', 'そら', 'sky', 12),
('ja', 'た', 'ta', 'Like "ta" in "tap"', 'たまご', 'egg', 13),
('ja', 'な', 'na', 'Like English "na"', 'なつ', 'summer', 14),
('ja', 'は', 'ha', 'Like English "ha"', 'はな', 'flower', 15);

-- ===== Essential survival phrases =====

insert into survival_phrases (language, category, phrase, translation, pronunciation, order_index) values
-- German
('de', 'greetings', 'Hallo', 'Hello', 'HAH-loh', 1),
('de', 'greetings', 'Guten Morgen', 'Good morning', 'GOO-ten MOR-gen', 2),
('de', 'greetings', 'Auf Wiedersehen', 'Goodbye', 'owf VEE-der-zayn', 3),
('de', 'essentials', 'Bitte', 'Please', 'BIT-teh', 4),
('de', 'essentials', 'Danke', 'Thank you', 'DAHN-keh', 5),
('de', 'essentials', 'Ja / Nein', 'Yes / No', 'yah / nine', 6),
('de', 'essentials', 'Entschuldigung', 'Excuse me / Sorry', 'ent-SHOOL-dee-goong', 7),
('de', 'essentials', 'Ich verstehe nicht', 'I don''t understand', 'ikh fer-SHTAY-eh nikht', 8),
('de', 'essentials', 'Sprechen Sie Englisch?', 'Do you speak English?', 'SHPREKH-en zee ENG-lish', 9),
('de', 'emergency', 'Hilfe!', 'Help!', 'HIL-feh', 10),
('de', 'emergency', 'Ruf einen Krankenwagen!', 'Call an ambulance!', 'roof EYE-nen KRAHN-ken-vah-gen', 11),
('de', 'dining', 'Die Rechnung, bitte', 'The bill, please', 'dee REKH-noong BIT-teh', 12),
('de', 'directions', 'Wo ist die Toilette?', 'Where is the bathroom?', 'voh ist dee toy-LET-eh', 13),
('de', 'directions', 'Wie viel kostet das?', 'How much does this cost?', 'vee feel KOS-tet dahs', 14),
-- Spanish
('es', 'greetings', 'Hola', 'Hello', 'OH-lah', 1),
('es', 'greetings', 'Buenos días', 'Good morning', 'BWAY-nos DEE-ahs', 2),
('es', 'greetings', 'Adiós', 'Goodbye', 'ah-DYOS', 3),
('es', 'essentials', 'Por favor', 'Please', 'por fah-VOR', 4),
('es', 'essentials', 'Gracias', 'Thank you', 'GRAH-syahs', 5),
('es', 'essentials', 'Sí / No', 'Yes / No', 'see / no', 6),
('es', 'essentials', 'Perdón / Lo siento', 'Excuse me / Sorry', 'per-DOHN / lo SYEN-toh', 7),
('es', 'essentials', 'No entiendo', 'I don''t understand', 'no en-TYEN-doh', 8),
('es', 'essentials', '¿Hablas inglés?', 'Do you speak English?', 'AH-blahs een-GLES', 9),
('es', 'emergency', '¡Ayuda!', 'Help!', 'ah-YOO-dah', 10),
('es', 'emergency', 'Llama una ambulancia', 'Call an ambulance', 'YAH-mah OO-nah ahm-boo-LAHN-syah', 11),
('es', 'dining', 'La cuenta, por favor', 'The bill, please', 'lah KWEN-tah por fah-VOR', 12),
('es', 'directions', '¿Dónde está el baño?', 'Where is the bathroom?', 'DOHN-deh es-TAH el BAH-nyoh', 13),
('es', 'directions', '¿Cuánto cuesta esto?', 'How much does this cost?', 'KWAHN-toh KWES-tah ES-toh', 14),
-- French
('fr', 'greetings', 'Bonjour', 'Hello', 'bohn-ZHOOR', 1),
('fr', 'greetings', 'Bonsoir', 'Good evening', 'bohn-SWAHR', 2),
('fr', 'greetings', 'Au revoir', 'Goodbye', 'oh reh-VWAHR', 3),
('fr', 'essentials', 'S''il vous plaît', 'Please', 'seel voo PLEH', 4),
('fr', 'essentials', 'Merci', 'Thank you', 'mehr-SEE', 5),
('fr', 'essentials', 'Oui / Non', 'Yes / No', 'wee / nohn', 6),
('fr', 'essentials', 'Excusez-moi / Pardon', 'Excuse me / Sorry', 'ex-koo-zay MWAH / par-DOHN', 7),
('fr', 'essentials', 'Je ne comprends pas', 'I don''t understand', 'zhuh nuh kohm-PRAHN pah', 8),
('fr', 'essentials', 'Parlez-vous anglais?', 'Do you speak English?', 'par-lay voo ahn-GLEH', 9),
('fr', 'emergency', 'Au secours!', 'Help!', 'oh suh-KOOR', 10),
('fr', 'emergency', 'Appelez une ambulance', 'Call an ambulance', 'ah-play oon ahm-boo-LAHNS', 11),
('fr', 'dining', 'L''addition, s''il vous plaît', 'The bill, please', 'lah-dee-SYOHN seel voo PLEH', 12),
('fr', 'directions', 'Où sont les toilettes?', 'Where is the bathroom?', 'oo sohn lay twah-LET', 13),
('fr', 'directions', 'Combien ça coûte?', 'How much does this cost?', 'kohm-byahn sah KOOT', 14),
-- Hindi
('hi', 'greetings', 'नमस्ते', 'Hello', 'nuh-muh-STAY', 1),
('hi', 'greetings', 'शुभ प्रभात', 'Good morning', 'shoobh pruh-BHAHT', 2),
('hi', 'greetings', 'अलविदा', 'Goodbye', 'uhl-vih-DAH', 3),
('hi', 'essentials', 'कृपया', 'Please', 'krip-YAH', 4),
('hi', 'essentials', 'धन्यवाद', 'Thank you', 'dhun-yuh-VAHD', 5),
('hi', 'essentials', 'हाँ / नहीं', 'Yes / No', 'haan / nuh-HEEN', 6),
('hi', 'essentials', 'माफ़ कीजिए', 'Excuse me / Sorry', 'maaf KEE-jee-eh', 7),
('hi', 'essentials', 'मुझे समझ नहीं आया', 'I don''t understand', 'moo-jheh suh-MUJH nuh-HEEN aa-YAH', 8),
('hi', 'essentials', 'क्या आप अंग्रेज़ी बोलते हैं?', 'Do you speak English?', 'kyaa aap un-gray-ZEE bol-teh hain', 9),
('hi', 'emergency', 'बचाओ!', 'Help!', 'buh-CHAH-oh', 10),
('hi', 'emergency', 'एम्बुलेंस बुलाओ', 'Call an ambulance', 'am-boo-LENS boo-LAH-oh', 11),
('hi', 'dining', 'बिल दीजिए', 'The bill, please', 'bill DEE-jee-eh', 12),
('hi', 'directions', 'बाथरूम कहाँ है?', 'Where is the bathroom?', 'BATH-room kuh-HAAN hai', 13),
('hi', 'directions', 'यह कितने का है?', 'How much does this cost?', 'yeh KIT-neh kaa hai', 14),
-- Japanese
('ja', 'greetings', 'こんにちは', 'Hello', 'kon-nee-chee-wah', 1),
('ja', 'greetings', 'おはようございます', 'Good morning', 'oh-hah-yoh goh-zai-mahs', 2),
('ja', 'greetings', 'さようなら', 'Goodbye', 'sah-yoh-nah-rah', 3),
('ja', 'essentials', 'お願いします', 'Please', 'oh-neh-gai shee-mahs', 4),
('ja', 'essentials', 'ありがとうございます', 'Thank you', 'ah-ree-gah-toh goh-zai-mahs', 5),
('ja', 'essentials', 'はい / いいえ', 'Yes / No', 'hai / ee-eh', 6),
('ja', 'essentials', 'すみません', 'Excuse me / Sorry', 'soo-mee-mah-sen', 7),
('ja', 'essentials', 'わかりません', 'I don''t understand', 'wah-kah-ree-mah-sen', 8),
('ja', 'essentials', '英語を話せますか?', 'Do you speak English?', 'ay-goh oh hah-nah-seh-mahs kah', 9),
('ja', 'emergency', '助けて!', 'Help!', 'tahs-keh-teh', 10),
('ja', 'emergency', '救急車を呼んでください', 'Call an ambulance', 'kyoo-kyoo-shah oh yon-deh koo-dah-sai', 11),
('ja', 'dining', 'お会計をお願いします', 'The bill, please', 'oh-kai-kay oh oh-neh-gai shee-mahs', 12),
('ja', 'directions', 'トイレはどこですか?', 'Where is the bathroom?', 'toy-reh wah doh-koh dess kah', 13),
('ja', 'directions', 'いくらですか?', 'How much does this cost?', 'ee-koo-rah dess kah', 14);
-- <<< END seed_foundations.sql <<<
