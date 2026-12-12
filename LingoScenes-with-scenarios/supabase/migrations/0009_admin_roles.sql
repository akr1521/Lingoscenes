-- Admin authorization support for web dashboard and protected admin APIs.
-- Keep role assignment server-side only; clients must never self-promote.

alter table profiles
  add column if not exists role text not null default 'user';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'profiles_role_check'
  ) then
    alter table profiles
      add constraint profiles_role_check check (role in ('user', 'admin'));
  end if;
end $$;

create index if not exists idx_profiles_role on profiles(role);
