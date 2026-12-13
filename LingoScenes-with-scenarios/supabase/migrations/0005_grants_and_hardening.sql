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
