-- User activation state for admin moderation controls.
-- `is_active = false` is a soft-deactivation marker managed from admin APIs.

alter table profiles
  add column if not exists is_active boolean not null default true;

alter table profiles
  add column if not exists deactivated_at timestamptz;

create index if not exists idx_profiles_is_active on profiles(is_active);
