create type learning_goal_reason as enum (
  'relationship',
  'family',
  'travel',
  'work',
  'living_abroad',
  'culture',
  'curious'
);

create type learning_interest as enum (
  'speaking',
  'understanding',
  'reading',
  'vocabulary',
  'pronunciation'
);

-- These fields back the onboarding motivation/interests steps; existing row-level profiles policies already cover them, so no RLS changes are needed.
alter table profiles add column learning_goal learning_goal_reason;
alter table profiles add column learning_interests learning_interest[] not null default '{}';
