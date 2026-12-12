-- Run after 0007_pronunciation_feedback.sql.
-- Upload matching files to the public `media` Storage bucket before enabling drills.

insert into minimal_pairs (
  language, pair_key, label, description, prompt, first_option, second_option,
  correct_answer, left_character_id, right_character_id, correct_character_id,
  audio_path, order_index, sort_order
)
select
  seed.language, seed.pair_key, seed.label, seed.description, seed.prompt,
  seed.first_option, seed.second_option, seed.correct_answer,
  left_character.id, right_character.id, correct_character.id,
  seed.audio_path, seed.sort_order, seed.sort_order
from (
  values
    ('de', 'u_vs_ue', 'u vs ü', 'Round your lips for ü; keep them relaxed for u.', 'Which vowel sound did you hear?', 'ü', 'u', 'ü', 'foundations/de/minimal-pairs/ue.mp3', 1),
    ('fr', 'nasal_an_en', 'an vs en', 'French nasal vowels change with mouth shape and lip rounding.', 'Which nasal vowel did you hear?', 'an', 'en', 'an', 'foundations/fr/minimal-pairs/an.mp3', 1),
    ('fr', 'nasal_en_on', 'en vs on', 'French nasal vowels change with mouth shape and lip rounding.', 'Which nasal vowel did you hear?', 'en', 'on', 'on', 'foundations/fr/minimal-pairs/on.mp3', 2),
    ('hi', 'retroflex_ta_vs_dental_ta', 'ट vs त', 'Retroflex ट curls the tongue back; dental त touches the teeth.', 'Which t sound did you hear?', 'ट', 'त', 'ट', 'foundations/hi/minimal-pairs/retroflex-ta.mp3', 1),
    ('es', 'tap_r_vs_rolled_rr', 'r vs rr', 'Spanish r is tapped once; rr is rolled.', 'Which r sound did you hear?', 'r', 'rr', 'rr', 'foundations/es/minimal-pairs/rolled-rr.mp3', 1),
    ('ja', 'shi_vs_su', 'し vs す', 'し is shi, while す is su.', 'Which sound did you hear?', 'し', 'す', 'し', 'foundations/ja/minimal-pairs/shi.mp3', 1)
) as seed(language, pair_key, label, description, prompt, first_option, second_option, correct_answer, audio_path, sort_order)
join alphabet_characters left_character on left_character.language = seed.language and left_character.character = seed.first_option
join alphabet_characters right_character on right_character.language = seed.language and right_character.character = seed.second_option
join alphabet_characters correct_character on correct_character.language = seed.language and correct_character.character = seed.correct_answer
on conflict (language, pair_key) do update set
  label = excluded.label,
  description = excluded.description,
  prompt = excluded.prompt,
  first_option = excluded.first_option,
  second_option = excluded.second_option,
  correct_answer = excluded.correct_answer,
  left_character_id = excluded.left_character_id,
  right_character_id = excluded.right_character_id,
  correct_character_id = excluded.correct_character_id,
  audio_path = excluded.audio_path,
  order_index = excluded.order_index,
  sort_order = excluded.sort_order;
