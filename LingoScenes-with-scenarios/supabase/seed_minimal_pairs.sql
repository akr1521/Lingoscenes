-- Run after seed_foundations.sql and 0007_pronunciation_feedback.sql.
-- Every row joins alphabet_characters by language and character, so the
-- minimal_pairs table always holds relational character references.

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
    -- German
    ('de', 'u_vs_ue', 'u vs ü', 'Round your lips for ü; keep them relaxed for u.', 'Which vowel sound did you hear?', 'ü', 'u', 'ü', 'foundations/de/minimal-pairs/u-vs-ue.mp3', 1),
    ('de', 'o_vs_oe', 'o vs ö', 'ö is pronounced with rounded lips farther forward than o.', 'Which vowel sound did you hear?', 'o', 'ö', 'ö', 'foundations/de/minimal-pairs/o-vs-oe.mp3', 2),
    ('de', 'a_vs_ae', 'a vs ä', 'ä is a fronted vowel, while a is more open and back.', 'Which vowel sound did you hear?', 'a', 'ä', 'ä', 'foundations/de/minimal-pairs/a-vs-ae.mp3', 3),
    ('de', 'ich_ch_vs_ach_ch', 'ich-Laut vs ach-Laut', 'The ch in ich is fronted; the ch in Bach is made farther back.', 'Which ch sound did you hear?', 'ch (ich)', 'ch (ach)', 'ch (ich)', 'foundations/de/minimal-pairs/ich-vs-ach-ch.mp3', 4),
    ('de', 's_vs_sz', 's vs ß', 's can vary by position; ß marks a sharp unvoiced s after a long vowel.', 'Which s sound did you hear?', 's', 'ß', 'ß', 'foundations/de/minimal-pairs/s-vs-sz.mp3', 5),
    ('de', 'ei_vs_ie', 'ei vs ie', 'ei sounds like English eye; ie sounds like long ee.', 'Which vowel combination did you hear?', 'ei', 'ie', 'ie', 'foundations/de/minimal-pairs/ei-vs-ie.mp3', 6),
    -- Spanish
    ('es', 'tap_r_vs_rolled_rr', 'r vs rr', 'r is tapped once; rr is rolled or trilled.', 'Which r sound did you hear?', 'r', 'rr', 'rr', 'foundations/es/minimal-pairs/r-vs-rr.mp3', 1),
    ('es', 'n_vs_n_tilde', 'n vs ñ', 'ñ is a palatal ny sound, unlike a regular n.', 'Which n sound did you hear?', 'n', 'ñ', 'ñ', 'foundations/es/minimal-pairs/n-vs-n-tilde.mp3', 2),
    ('es', 'b_vs_v', 'b vs v', 'Spanish b and v are usually the same soft b-like sound; learn the spelling contrast.', 'Which spelling sound did you hear?', 'b', 'v', 'b', 'foundations/es/minimal-pairs/b-vs-v.mp3', 3),
    ('es', 'j_vs_ll', 'j vs ll', 'j is a throat h sound; ll is commonly a y sound.', 'Which consonant sound did you hear?', 'j', 'll', 'j', 'foundations/es/minimal-pairs/j-vs-ll.mp3', 4),
    ('es', 'e_vs_i', 'e vs i', 'Spanish e and i are pure vowels without an English-style glide.', 'Which vowel did you hear?', 'e', 'i', 'i', 'foundations/es/minimal-pairs/e-vs-i.mp3', 5),
    ('es', 'll_vs_y', 'll vs y', 'In many varieties ll and y merge, but regional pronunciation can differ.', 'Which regional sound did you hear?', 'll', 'y', 'y', 'foundations/es/minimal-pairs/ll-vs-y.mp3', 6),
    -- French
    ('fr', 'nasal_an_en', 'an vs en', 'Both spellings usually share a nasal vowel in standard French; this drill builds spelling awareness.', 'Which nasal vowel spelling did you hear?', 'an', 'en', 'an', 'foundations/fr/minimal-pairs/an-vs-en.mp3', 1),
    ('fr', 'nasal_en_on', 'en vs on', 'on is more rounded than the an/en nasal vowel.', 'Which nasal vowel did you hear?', 'en', 'on', 'on', 'foundations/fr/minimal-pairs/en-vs-on.mp3', 2),
    ('fr', 'u_vs_ou', 'u vs ou', 'u is made with rounded lips and a front tongue; ou is like English oo.', 'Which vowel did you hear?', 'u', 'ou', 'u', 'foundations/fr/minimal-pairs/u-vs-ou.mp3', 3),
    ('fr', 'e_acute_vs_e_grave', 'é vs è', 'é is a closed e; è is a more open e.', 'Which e vowel did you hear?', 'é', 'è/ê', 'é', 'foundations/fr/minimal-pairs/e-acute-vs-e-grave.mp3', 4),
    ('fr', 'j_vs_ch', 'j vs ch', 'j is voiced like the s in measure; ch is unvoiced like sh.', 'Which consonant did you hear?', 'j', 'ch', 'ch', 'foundations/fr/minimal-pairs/j-vs-ch.mp3', 5),
    ('fr', 'r_vs_h', 'guttural r practice', 'French r is made in the throat; h is normally silent.', 'Which sound did you hear?', 'r', 'h', 'r', 'foundations/fr/minimal-pairs/r-vs-h.mp3', 6),
    -- Hindi
    ('hi', 'retroflex_ta_vs_dental_ta', 'ट vs त', 'ट curls the tongue back; dental त touches the teeth.', 'Which t sound did you hear?', 'ट', 'त', 'ट', 'foundations/hi/minimal-pairs/retroflex-ta-vs-dental-ta.mp3', 1),
    ('hi', 'retroflex_da_vs_dental_da', 'ड vs द', 'ड curls the tongue back; dental द touches the teeth.', 'Which d sound did you hear?', 'ड', 'द', 'ड', 'foundations/hi/minimal-pairs/retroflex-da-vs-dental-da.mp3', 2),
    ('hi', 'ka_vs_kha', 'क vs ख', 'ख adds an audible puff of air after क.', 'Which k sound did you hear?', 'क', 'ख', 'ख', 'foundations/hi/minimal-pairs/ka-vs-kha.mp3', 3),
    ('hi', 'ta_vs_tha', 'त vs थ', 'थ is aspirated, while त is unaspirated.', 'Which dental t sound did you hear?', 'त', 'थ', 'थ', 'foundations/hi/minimal-pairs/ta-vs-tha.mp3', 4),
    ('hi', 'ga_vs_gha', 'ग vs घ', 'घ adds aspiration after the g sound.', 'Which g sound did you hear?', 'ग', 'घ', 'घ', 'foundations/hi/minimal-pairs/ga-vs-gha.mp3', 5),
    ('hi', 'cha_vs_chha', 'च vs छ', 'छ adds a stronger burst of air than च.', 'Which ch sound did you hear?', 'च', 'छ', 'छ', 'foundations/hi/minimal-pairs/cha-vs-chha.mp3', 6),
    -- Japanese
    ('ja', 'shi_vs_su', 'し vs す', 'し is shi; す is su with a less rounded vowel.', 'Which sound did you hear?', 'し', 'す', 'し', 'foundations/ja/minimal-pairs/shi-vs-su.mp3', 1),
    ('ja', 'tsu_vs_su', 'つ vs す', 'つ starts with ts, while す starts with s.', 'Which sound did you hear?', 'つ', 'す', 'つ', 'foundations/ja/minimal-pairs/tsu-vs-su.mp3', 2),
    ('ja', 'ra_vs_na', 'ら vs な', 'ら uses a quick tongue flap; な is a nasal n sound.', 'Which sound did you hear?', 'ら', 'な', 'ら', 'foundations/ja/minimal-pairs/ra-vs-na.mp3', 3),
    ('ja', 'o_vs_long_o', 'お vs おう', 'おう holds the o vowel for an extra mora, or beat.', 'Which vowel length did you hear?', 'お', 'おう', 'おう', 'foundations/ja/minimal-pairs/o-vs-long-o.mp3', 4),
    ('ja', 'ka_vs_ga', 'か vs が', 'が is the voiced counterpart of か.', 'Which k/g sound did you hear?', 'か', 'が', 'が', 'foundations/ja/minimal-pairs/ka-vs-ga.mp3', 5),
    ('ja', 'sa_vs_za', 'さ vs ざ', 'ざ is the voiced counterpart of さ.', 'Which s/z sound did you hear?', 'さ', 'ざ', 'ざ', 'foundations/ja/minimal-pairs/sa-vs-za.mp3', 6)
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
