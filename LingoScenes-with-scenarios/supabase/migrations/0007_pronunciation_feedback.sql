-- Enrich Foundations pronunciation data with relational minimal pairs and
-- reusable pronunciation attempts. Existing minimal-pair attempts are preserved.

alter table minimal_pairs
  add column pair_key text,
  add column label text,
  add column description text,
  add column left_character_id uuid references alphabet_characters(id),
  add column right_character_id uuid references alphabet_characters(id),
  add column correct_character_id uuid references alphabet_characters(id),
  add column sort_order integer;

-- These contrast characters are required to create relational pairs for the
-- original Foundations seed data.
insert into alphabet_characters (
  language, character, romanization, pronunciation_guide, example_word, example_translation, order_index
)
select language, character, romanization, pronunciation_guide, example_word, example_translation, order_index
from (
  values
    ('de', 'u', 'u', 'Like "oo" in "book"', 'gut', 'good', 11),
    ('fr', 'an', 'ah(n)', 'Nasal vowel with an open mouth', 'sans', 'without', 11),
    ('fr', 'en', 'ah(n)', 'Nasal vowel, similar to "an" in standard French', 'enfant', 'child', 12),
    ('fr', 'on', 'oh(n)', 'Nasal vowel with rounded lips', 'nom', 'name', 13),
    ('hi', 'ट', 'ṭa', 'Retroflex "t" — tongue curls back', 'टमाटर', 'tomato', 16),
    ('es', 'r', 'r', 'Single tapped r', 'pero', 'but', 11),
    ('es', 'rr', 'rr', 'Strong rolled r', 'perro', 'dog', 12)
) as contrasts(language, character, romanization, pronunciation_guide, example_word, example_translation, order_index)
where not exists (
  select 1
  from alphabet_characters
  where alphabet_characters.language = contrasts.language
    and alphabet_characters.character = contrasts.character
);

update minimal_pairs pair
set
  pair_key = case
    when pair.language = 'de' then 'u_vs_ue'
    when pair.language = 'fr' and pair.order_index = 1 then 'nasal_an_en'
    when pair.language = 'fr' and pair.order_index = 2 then 'nasal_en_on'
    when pair.language = 'hi' then 'retroflex_ta_vs_dental_ta'
    when pair.language = 'es' then 'tap_r_vs_rolled_rr'
    when pair.language = 'ja' then 'shi_vs_su'
  end,
  label = case
    when pair.language = 'de' then 'u vs ü'
    when pair.language = 'fr' and pair.order_index = 1 then 'an vs en'
    when pair.language = 'fr' and pair.order_index = 2 then 'en vs on'
    when pair.language = 'hi' then 'ट vs त'
    when pair.language = 'es' then 'r vs rr'
    when pair.language = 'ja' then 'し vs す'
  end,
  description = case
    when pair.language = 'de' then 'Round your lips for ü; keep them relaxed for u.'
    when pair.language = 'fr' then 'French nasal vowels change with mouth shape and lip rounding.'
    when pair.language = 'hi' then 'Retroflex ट curls the tongue back; dental त touches the teeth.'
    when pair.language = 'es' then 'Spanish r is tapped once; rr is rolled.'
    when pair.language = 'ja' then 'し is shi, while す is su.'
  end,
  left_character_id = left_character.id,
  right_character_id = right_character.id,
  correct_character_id = correct_character.id,
  sort_order = pair.order_index
from alphabet_characters left_character,
     alphabet_characters right_character,
     alphabet_characters correct_character
where left_character.language = pair.language
  and left_character.character = pair.first_option
  and right_character.language = pair.language
  and right_character.character = pair.second_option
  and correct_character.language = pair.language
  and correct_character.character = pair.correct_answer;

alter table minimal_pairs
  alter column pair_key set not null,
  alter column label set not null,
  alter column left_character_id set not null,
  alter column right_character_id set not null,
  alter column correct_character_id set not null,
  alter column sort_order set not null;

alter table minimal_pairs
  add constraint minimal_pairs_language_pair_key_key unique (language, pair_key),
  add constraint minimal_pairs_correct_character_check
    check (correct_character_id in (left_character_id, right_character_id));

create or replace function validate_minimal_pair_character_language()
returns trigger
language plpgsql
as $$
begin
  if exists (
    select 1
    from alphabet_characters
    where id in (new.left_character_id, new.right_character_id, new.correct_character_id)
      and language <> new.language
  ) then
    raise exception 'Minimal-pair characters must match the pair language';
  end if;
  return new;
end;
$$;

create trigger minimal_pairs_character_language
  before insert or update of language, left_character_id, right_character_id, correct_character_id
  on minimal_pairs
  for each row execute function validate_minimal_pair_character_language();

alter table pronunciation_attempts
  add column language text,
  add column content_type text,
  add column content_id uuid,
  add column self_rating smallint,
  add column duration_ms integer,
  add column storage_path text;

update pronunciation_attempts attempt
set
  language = pair.language,
  content_type = 'minimal_pair',
  content_id = attempt.minimal_pair_id
from minimal_pairs pair
where pair.id = attempt.minimal_pair_id;

alter table pronunciation_attempts
  alter column minimal_pair_id drop not null,
  alter column selected_answer drop not null,
  alter column correct drop not null,
  alter column language set not null,
  alter column content_type set not null,
  alter column content_id set not null;

alter table pronunciation_attempts
  add constraint pronunciation_attempts_content_type_check
    check (content_type in ('alphabet', 'phrase', 'minimal_pair')),
  add constraint pronunciation_attempts_self_rating_check
    check (self_rating between 1 and 5),
  add constraint pronunciation_attempts_duration_check
    check (duration_ms is null or duration_ms >= 0),
  add constraint pronunciation_attempts_minimal_pair_check
    check (
      (content_type = 'minimal_pair' and minimal_pair_id is not null)
      or (content_type <> 'minimal_pair' and minimal_pair_id is null)
    );

drop policy "pronunciation_attempts_all_own" on pronunciation_attempts;
create policy "pronunciation_attempts_select_own" on pronunciation_attempts
  for select using (auth.uid() = user_id);
create policy "pronunciation_attempts_insert_own" on pronunciation_attempts
  for insert with check (auth.uid() = user_id);

insert into storage.buckets (id, name, public)
values ('pronunciation-recordings', 'pronunciation-recordings', false)
on conflict (id) do update set public = false;

create policy "pronunciation_recordings_insert_own" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'pronunciation-recordings'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "pronunciation_recordings_select_own" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'pronunciation-recordings'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
