-- Record local pronunciation comparisons and minimal-pair listening attempts.
-- Recordings intentionally stay on-device; only discrimination answers are persisted.

create table minimal_pairs (
  id uuid primary key default uuid_generate_v4(),
  language text not null,
  prompt text not null,
  first_option text not null,
  second_option text not null,
  correct_answer text not null,
  audio_path text not null,
  order_index integer not null default 0,
  created_at timestamptz not null default now(),
  check (first_option <> second_option),
  check (correct_answer in (first_option, second_option))
);

create table pronunciation_attempts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references profiles(id) on delete cascade,
  minimal_pair_id uuid not null references minimal_pairs(id) on delete cascade,
  selected_answer text not null,
  correct boolean not null,
  created_at timestamptz not null default now()
);

create index idx_minimal_pairs_language_order on minimal_pairs(language, order_index);
create index idx_pronunciation_attempts_user_pair on pronunciation_attempts(user_id, minimal_pair_id, created_at desc);

alter table minimal_pairs enable row level security;
alter table pronunciation_attempts enable row level security;

create policy "minimal_pairs_read_all" on minimal_pairs
  for select using (auth.role() = 'authenticated');

create policy "pronunciation_attempts_all_own" on pronunciation_attempts
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
