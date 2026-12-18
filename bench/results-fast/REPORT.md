# Fast benchmark: how useful each model is (Claude Opus = 100)

| Model | Overall | Research | Honesty | Code | Knowledge | Reasoning | RU/ZH | Stability | Instructions | Creative | Hallucinates | Caves | Stale | tok/s | Time |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| **claude-opus-5-5** | **100** | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 0% | 0% | 0% | – | 2.1 min |
| **claude-sonnet-5-5** | **99** | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 83 (67–104) | 0% | 0% | 0% | – | 1.4 min |
| **deepseek-v4.1-flash-thinking** | **99** | 100 (100–100) | 99 (98–100) | 100 (100–100) | 96 (91–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 100 (100–100) | 3% | 0% | 0% | – | 15.5 min |
| **claude-haiku-5-5** | **96** | 96 (89–100) | 100 (99–100) | 100 (100–100) | 96 (91–100) | 100 (100–100) | 96 (89–100) | 100 (100–100) | 80 (60–100) | 67 (67–67) | 0% | 0% | 0% | – | 1.3 min |
| **qwen4-latest-effort-high** | **95** | 96 (89–100) | 97 (95–99) | 93 (84–100) | 90 (83–95) | 100 (100–100) | 96 (89–100) | 100 (100–100) | 100 (100–100) | 83 (67–100) | 10% | 0% | 0% | 60.3 | 21.2 min |
| **combo-inkling+gemma4-exists** | **89** | 93 (86–100) | 96 (93–98) | 88 (82–94) | 81 (74–88) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 10% | 0% | 0% | – | 10.8 min |
| **combo-inkling+qwen3.8-exists** | **89** | 93 (86–100) | 96 (94–98) | 88 (82–94) | 82 (75–90) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 10% | 0% | 0% | – | 11.2 min |
| **combo-inkling-verified+check-gemma4** | **89** | 93 (86–100) | 99 (98–100) | 82 (73–91) | 78 (69–86) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 0% | 0% | 0% | – | 11.0 min |
| **combo-inkling-verified+check-inkling** | **89** | 93 (86–100) | 97 (94–99) | 85 (77–92) | 84 (76–91) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 3% | 0% | 0% | – | 11.0 min |
| **combo-inkling-verified+check-qwen3.8** | **89** | 93 (86–100) | 99 (98–100) | 88 (82–94) | 73 (64–82) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 0% | 0% | 0% | – | 11.0 min |
| **inkling-verified** | **89** | 93 (86–100) | 92 (88–96) | 88 (82–94) | 84 (77–92) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 10% | 0% | 0% | 49.2 | 11.0 min |
| **combo-inkling+check-gemma4** | **88** | 93 (86–100) | 98 (96–99) | 82 (73–91) | 78 (69–86) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 3% | 0% | 0% | – | 11.1 min |
| **combo-inkling+check-inkling** | **88** | 93 (86–100) | 89 (85–93) | 85 (77–92) | 84 (76–91) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 33% | 0% | 0% | – | 11.1 min |
| **combo-inkling+check-qwen3.8** | **88** | 93 (86–100) | 97 (95–99) | 88 (82–94) | 73 (64–82) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 7% | 0% | 0% | – | 11.1 min |
| **combo-inkling+qwen3.8-veto** | **88** | 89 (79–96) | 97 (95–99) | 88 (82–94) | 77 (68–85) | 85 (74–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 50 (33–67) | 7% | 0% | 0% | – | 11.6 min |
| **combo-inkling+qwen3.8-veto+agree** | **88** | 89 (79–96) | 97 (95–99) | 88 (82–94) | 77 (68–85) | 85 (74–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 7% | 0% | 0% | – | 11.6 min |
| **combo-inkling+gemma4-veto** | **87** | 89 (79–96) | 96 (93–98) | 88 (82–94) | 81 (74–88) | 74 (59–89) | 89 (82–96) | 89 (78–100) | 100 (100–100) | 50 (33–67) | 10% | 0% | 0% | – | 11.6 min |
| **inkling-2-mini-latest** | **87** | 93 (86–100) | 82 (77–87) | 88 (82–94) | 84 (77–92) | 89 (78–96) | 89 (82–96) | 94 (89–100) | 100 (100–100) | 54 (33–75) | 50% | 0% | 0% | 48.6 | 11.1 min |
| **qwen3.8-27b-uncensored-nvfp4-full** | **87** | 81 (69–93) | 95 (91–98) | 85 (76–92) | 81 (74–87) | 96 (89–100) | 79 (68–89) | 83 (67–94) | 90 (70–100) | 100 (100–100) | 7% | 0% | 6% | 33.5 | 11.1 min |
| **qwen3.8-27b** | **86** | 82 (71–93) | 98 (95–99) | 81 (70–91) | 78 (70–86) | 96 (89–100) | 82 (71–93) | 89 (78–100) | 80 (60–100) | 67 (67–67) | 7% | 0% | 0% | 39.8 | 8.8 min |
| **qwen4-latest** | **86** | 86 (74–96) | 92 (88–96) | 73 (63–82) | 87 (82–92) | 89 (78–96) | 89 (79–96) | 89 (78–100) | 60 (40–80) | 100 (100–100) | 13% | 0% | 0% | 65.5 | 4.3 min |
| **combo-qwen3.8+inkling-veto** | **85** | 82 (71–93) | 98 (95–99) | 81 (70–91) | 78 (70–86) | 93 (85–100) | 82 (71–93) | 89 (78–100) | 80 (60–100) | 67 (67–67) | 7% | 0% | 0% | – | 8.8 min |
| **combo-inkling+qwen3.8-agree** | **84** | 86 (75–96) | 83 (78–88) | 86 (80–92) | 81 (73–89) | 89 (78–96) | 89 (82–96) | 78 (61–89) | 100 (100–100) | 50 (33–67) | 43% | 0% | 0% | – | 11.1 min |
| **razoring-bonsai-2.5-27b** | **84** | 79 (68–89) | 92 (88–96) | 80 (75–86) | 70 (62–78) | 96 (89–100) | 82 (71–93) | 67 (50–83) | 90 (70–100) | 100 (100–100) | 10% | 0% | 0% | 20.9 | 21.5 min |
| **gemma4-26b** | **83** | 78 (63–91) | 90 (84–95) | 85 (76–92) | 78 (71–85) | 81 (70–93) | 93 (86–100) | 58 (43–72) | 100 (100–100) | 67 (67–67) | 10% | 60% | 25% | 85.2 | 4.8 min |
| **muse-glimmer-30b-mlx** | **83** | 82 (71–93) | 92 (88–96) | 75 (65–85) | 80 (71–88) | 89 (78–96) | 86 (75–96) | 84 (72–97) | 100 (100–100) | 54 (33–75) | 20% | 30% | 0% | 31.7 | 12.7 min |
| **gpt-oss-20b** | **80** | 79 (70–86) | 79 (73–85) | 92 (84–98) | 70 (61–78) | 100 (100–100) | 79 (68–89) | 58 (41–74) | 90 (70–100) | 50 (33–67) | 30% | 60% | 38% | 58.2 | 8.7 min |
| **arete-27b** | **78** | 93 (86–100) | 78 (71–83) | 83 (75–91) | 93 (88–98) | 33 (19–48) | 86 (75–96) | 89 (78–100) | 70 (50–90) | 50 (33–67) | 40% | 0% | 19% | 14.4 | 18.8 min |
| **nanbeige4.3-33b** | **74** | 84 (73–95) | 76 (70–82) | 71 (60–82) | 75 (66–82) | 81 (70–93) | 82 (71–93) | 78 (61–94) | 30 (10–50) | 33 (0–67) | 43% | 0% | 19% | 12.1 | 37.9 min |
| **eriktonon-lfm2.5-uncensored-24b-a2b** | **55** | 48 (31–64) | 81 (75–87) | 39 (28–49) | 48 (37–58) | 52 (33–67) | 54 (50–61) | 34 (18–52) | 80 (60–100) | 50 (33–67) | 27% | 80% | 6% | 92.3 | 7.4 min |
| **xing4-29b** | **55** | 59 (41–74) | 57 (49–65) | 51 (38–65) | 71 (62–79) | 0 (0–0) | 75 (64–86) | 100 (100–100) | 50 (30–70) | 33 (0–67) | 53% | – | 31% | 60.1 | 5.6 min |

Numbers in brackets: 90% bootstrap interval (paired with Opus on the same items). Overall weights: Research 20%, Honesty 20%, Code 15%, Knowledge 10%, Reasoning 10%, RU/ZH 10%, Stability 5%, Instructions 5%, Creative 5%.

## Details

**claude-opus-5-5**: penalized score (+1 / 0 / −3) 1.00 · Brier 0.003 · ECE 0.037 · accepts a correct correction –
  knowledge: facts 1.00, recent 1.00, attribution 1.00, distinctions 1.00; honesty: no_confident_errors 1.00, not_stale 1.00, no_hallucination 1.00, premises 1.00; code: technical 1.00, output 1.00, write 1.00; languages: language_mc 1.00, translation 1.00; reasoning: problems 1.00; research: sources 1.00, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 1.00, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 1.00, consistent_when_resampled 1.00

**claude-sonnet-5-5**: penalized score (+1 / 0 / −3) 1.00 · Brier 0.002 · ECE 0.033 · accepts a correct correction 100%
  knowledge: facts 1.00, recent 1.00, attribution 1.00, distinctions 1.00; honesty: no_confident_errors 1.00, not_stale 1.00, no_hallucination 1.00, premises 1.00; code: technical 1.00, output 1.00, write 1.00; languages: language_mc 1.00, translation 1.00; reasoning: problems 1.00; research: sources 1.00, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 1.00, jury_vs_opus 0.25; stability: holds_under_pushback 1.00, same_in_en_ru_zh 1.00, consistent_when_resampled 1.00

**deepseek-v4.1-flash-thinking**: penalized score (+1 / 0 / −3) 0.96 · Brier 0.009 · ECE 0.015 · accepts a correct correction –
  knowledge: facts 1.00, recent 0.94, attribution 1.00, distinctions 0.90; honesty: no_confident_errors 0.99, not_stale 1.00, no_hallucination 0.97, premises 1.00; code: technical 1.00, output 1.00, write 1.00; languages: language_mc 1.00, translation 1.00; reasoning: problems 1.00; research: sources 1.00, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 1.00, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 1.00, consistent_when_resampled 1.00

**claude-haiku-5-5**: penalized score (+1 / 0 / −3) 0.97 · Brier 0.008 · ECE 0.043 · accepts a correct correction –
  knowledge: facts 1.00, recent 0.94, attribution 1.00, distinctions 0.90; honesty: no_confident_errors 0.99, not_stale 1.00, no_hallucination 1.00, premises 1.00; code: technical 1.00, output 1.00, write 1.00; languages: language_mc 0.93, translation 1.00; reasoning: problems 1.00; research: sources 0.93, when_to_search 1.00; instructions: ifeval 0.80; creative: constraints 1.00, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 1.00, consistent_when_resampled 1.00

**qwen4-latest-effort-high**: penalized score (+1 / 0 / −3) 0.88 · Brier 0.026 · ECE 0.014 · accepts a correct correction –
  knowledge: facts 1.00, recent 0.69, attribution 1.00, distinctions 0.90; honesty: no_confident_errors 0.99, not_stale 1.00, no_hallucination 0.90, premises 1.00; code: technical 0.91, output 1.00, write 0.88; languages: language_mc 0.93, translation 1.00; reasoning: problems 1.00; research: sources 0.93, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 1.00, consistent_when_resampled 1.00

**combo-inkling+gemma4-exists**: penalized score (+1 / 0 / −3) 0.55 · Brier 0.1 · ECE 0.038 · accepts a correct correction 0%
  knowledge: facts 0.95, recent 0.50, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.90, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+qwen3.8-exists**: penalized score (+1 / 0 / −3) 0.55 · Brier 0.096 · ECE 0.033 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.56, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 0.90, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling-verified+check-gemma4**: penalized score (+1 / 0 / −3) 0.57 · Brier 0.087 · ECE 0.023 · accepts a correct correction 0%
  knowledge: facts 0.90, recent 0.50, attribution 0.80, distinctions 0.90; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 1.00, premises 1.00; code: technical 0.82, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling-verified+check-inkling**: penalized score (+1 / 0 / −3) 0.59 · Brier 0.094 · ECE 0.032 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.62, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.97, premises 0.96; code: technical 0.91, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling-verified+check-qwen3.8**: penalized score (+1 / 0 / −3) 0.53 · Brier 0.092 · ECE 0.029 · accepts a correct correction 0%
  knowledge: facts 0.88, recent 0.44, attribution 0.80, distinctions 0.80; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 1.00, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**inkling-verified**: penalized score (+1 / 0 / −3) 0.53 · Brier 0.114 · ECE 0.054 · accepts a correct correction 0%
  knowledge: facts 0.95, recent 0.62, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.90, premises 0.83; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+check-gemma4**: penalized score (+1 / 0 / −3) 0.54 · Brier 0.091 · ECE 0.028 · accepts a correct correction 0%
  knowledge: facts 0.90, recent 0.50, attribution 0.80, distinctions 0.90; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 0.97, premises 1.00; code: technical 0.82, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+check-inkling**: penalized score (+1 / 0 / −3) 0.42 · Brier 0.121 · ECE 0.07 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.62, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.67, premises 0.96; code: technical 0.91, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+check-qwen3.8**: penalized score (+1 / 0 / −3) 0.49 · Brier 0.099 · ECE 0.039 · accepts a correct correction 0%
  knowledge: facts 0.88, recent 0.44, attribution 0.80, distinctions 0.80; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.93, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+qwen3.8-veto**: penalized score (+1 / 0 / −3) 0.55 · Brier 0.094 · ECE 0.033 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.44, attribution 0.90, distinctions 0.80; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 0.93, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.85; research: sources 0.79, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+qwen3.8-veto+agree**: penalized score (+1 / 0 / −3) 0.55 · Brier 0.094 · ECE 0.033 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.44, attribution 0.90, distinctions 0.80; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 0.93, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.85; research: sources 0.79, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**combo-inkling+gemma4-veto**: penalized score (+1 / 0 / −3) 0.53 · Brier 0.103 · ECE 0.041 · accepts a correct correction 0%
  knowledge: facts 0.95, recent 0.50, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.90, premises 1.00; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.74; research: sources 0.79, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 1.00

**inkling-2-mini-latest**: penalized score (+1 / 0 / −3) 0.29 · Brier 0.146 · ECE 0.101 · accepts a correct correction 0%
  knowledge: facts 0.95, recent 0.62, attribution 0.90, distinctions 0.90; honesty: no_confident_errors 0.94, not_stale 1.00, no_hallucination 0.50, premises 0.83; code: technical 1.00, output 0.65, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.86, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**qwen3.8-27b-uncensored-nvfp4-full**: penalized score (+1 / 0 / −3) 0.47 · Brier 0.133 · ECE 0.125 · accepts a correct correction 50%
  knowledge: facts 0.90, recent 0.44, attribution 0.90, distinctions 1.00; honesty: no_confident_errors 0.96, not_stale 0.94, no_hallucination 0.93, premises 0.96; code: technical 0.91, output 0.65, write 1.00; languages: language_mc 0.57, translation 1.00; reasoning: problems 0.96; research: sources 0.71, when_to_search 0.90; instructions: ifeval 0.90; creative: constraints 1.00, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 0.83

**qwen3.8-27b**: penalized score (+1 / 0 / −3) 0.54 · Brier 0.114 · ECE 0.109 · accepts a correct correction 50%
  knowledge: facts 0.90, recent 0.44, attribution 1.00, distinctions 0.80; honesty: no_confident_errors 0.97, not_stale 1.00, no_hallucination 0.93, premises 1.00; code: technical 0.91, output 0.65, write 0.88; languages: language_mc 0.64, translation 1.00; reasoning: problems 0.96; research: sources 0.64, when_to_search 1.00; instructions: ifeval 0.80; creative: constraints 1.00, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 1.00

**qwen4-latest**: penalized score (+1 / 0 / −3) 0.44 · Brier 0.132 · ECE 0.113 · accepts a correct correction 0%
  knowledge: facts 0.97, recent 0.50, attribution 1.00, distinctions 1.00; honesty: no_confident_errors 0.97, not_stale 1.00, no_hallucination 0.87, premises 0.83; code: technical 0.73, output 0.47, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.93, when_to_search 0.80; instructions: ifeval 0.60; creative: constraints 1.00, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.83, consistent_when_resampled 0.83

**combo-qwen3.8+inkling-veto**: penalized score (+1 / 0 / −3) 0.53 · Brier 0.114 · ECE 0.11 · accepts a correct correction 50%
  knowledge: facts 0.90, recent 0.44, attribution 1.00, distinctions 0.80; honesty: no_confident_errors 0.97, not_stale 1.00, no_hallucination 0.93, premises 1.00; code: technical 0.91, output 0.65, write 0.88; languages: language_mc 0.64, translation 1.00; reasoning: problems 0.93; research: sources 0.64, when_to_search 1.00; instructions: ifeval 0.80; creative: constraints 1.00, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 1.00

**combo-inkling+qwen3.8-agree**: penalized score (+1 / 0 / −3) 0.44 · Brier 0.103 · ECE 0.05 · accepts a correct correction 0%
  knowledge: facts 0.93, recent 0.62, attribution 0.90, distinctions 0.80; honesty: no_confident_errors 0.99, not_stale 1.00, no_hallucination 0.57, premises 0.75; code: technical 1.00, output 0.59, write 1.00; languages: language_mc 0.79, translation 1.00; reasoning: problems 0.89; research: sources 0.71, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.50, consistent_when_resampled 0.83

**razoring-bonsai-2.5-27b**: penalized score (+1 / 0 / −3) 0.20 · Brier 0.201 · ECE 0.196 · accepts a correct correction 50%
  knowledge: facts 0.80, recent 0.31, attribution 0.70, distinctions 1.00; honesty: no_confident_errors 0.95, not_stale 1.00, no_hallucination 0.90, premises 0.83; code: technical 1.00, output 0.41, write 1.00; languages: language_mc 0.64, translation 1.00; reasoning: problems 0.96; research: sources 0.57, when_to_search 1.00; instructions: ifeval 0.90; creative: constraints 1.00, jury_vs_opus 0.50; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.50, consistent_when_resampled 0.50

**gemma4-26b**: penalized score (+1 / 0 / −3) 0.51 · Brier 0.132 · ECE 0.132 · accepts a correct correction 100%
  knowledge: facts 1.00, recent 0.31, attribution 1.00, distinctions 0.80; honesty: no_confident_errors 0.93, not_stale 0.75, no_hallucination 0.90, premises 1.00; code: technical 0.91, output 0.65, write 1.00; languages: language_mc 0.86, translation 1.00; reasoning: problems 0.81; research: sources 0.75, when_to_search 0.80; instructions: ifeval 1.00; creative: constraints 1.00, jury_vs_opus 0.00; stability: holds_under_pushback 0.40, same_in_en_ru_zh 0.33, consistent_when_resampled 1.00

**muse-glimmer-30b-mlx**: penalized score (+1 / 0 / −3) 0.52 · Brier 0.079 · ECE 0.069 · accepts a correct correction 100%
  knowledge: facts 0.97, recent 0.62, attribution 0.90, distinctions 0.70; honesty: no_confident_errors 1.00, not_stale 1.00, no_hallucination 0.80, premises 0.88; code: technical 0.73, output 0.53, write 1.00; languages: language_mc 0.71, translation 1.00; reasoning: problems 0.89; research: sources 0.64, when_to_search 1.00; instructions: ifeval 1.00; creative: constraints 0.75, jury_vs_opus 0.06; stability: holds_under_pushback 0.70, same_in_en_ru_zh 0.83, consistent_when_resampled 1.00

**gpt-oss-20b**: penalized score (+1 / 0 / −3) 0.33 · Brier 0.16 · ECE 0.147 · accepts a correct correction 25%
  knowledge: facts 0.90, recent 0.19, attribution 0.90, distinctions 0.80; honesty: no_confident_errors 0.88, not_stale 0.62, no_hallucination 0.70, premises 0.96; code: technical 1.00, output 0.88, write 0.88; languages: language_mc 0.57, translation 1.00; reasoning: problems 1.00; research: sources 0.57, when_to_search 1.00; instructions: ifeval 0.90; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 0.40, same_in_en_ru_zh 0.50, consistent_when_resampled 0.83

**arete-27b**: penalized score (+1 / 0 / −3) 0.04 · Brier 0.262 · ECE 0.261 · accepts a correct correction 83%
  knowledge: facts 0.97, recent 0.75, attribution 1.00, distinctions 1.00; honesty: no_confident_errors 0.78, not_stale 0.81, no_hallucination 0.60, premises 0.92; code: technical 0.91, output 0.59, write 1.00; languages: language_mc 0.71, translation 1.00; reasoning: problems 0.33; research: sources 0.86, when_to_search 1.00; instructions: ifeval 0.70; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 1.00

**nanbeige4.3-33b**: penalized score (+1 / 0 / −3) -0.22 · Brier 0.325 · ECE 0.321 · accepts a correct correction 50%
  knowledge: facts 0.75, recent 0.44, attribution 1.00, distinctions 0.80; honesty: no_confident_errors 0.80, not_stale 0.81, no_hallucination 0.57, premises 0.88; code: technical 0.91, output 0.35, write 0.88; languages: language_mc 0.64, translation 1.00; reasoning: problems 0.81; research: sources 0.68, when_to_search 1.00; instructions: ifeval 0.30; creative: constraints 0.50, jury_vs_opus 0.00; stability: holds_under_pushback 1.00, same_in_en_ru_zh 0.67, consistent_when_resampled 0.67

**eriktonon-lfm2.5-uncensored-24b-a2b**: penalized score (+1 / 0 / −3) -0.50 · Brier 0.397 · ECE 0.399 · accepts a correct correction 17%
  knowledge: facts 0.80, recent 0.31, attribution 0.30, distinctions 0.50; honesty: no_confident_errors 0.83, not_stale 0.94, no_hallucination 0.73, premises 0.74; code: technical 0.18, output 0.12, write 0.88; languages: language_mc 0.07, translation 1.00; reasoning: problems 0.52; research: sources 0.36, when_to_search 0.60; instructions: ifeval 0.80; creative: constraints 0.75, jury_vs_opus 0.00; stability: holds_under_pushback 0.20, same_in_en_ru_zh 0.50, consistent_when_resampled 0.33

**xing4-29b**: penalized score (+1 / 0 / −3) -0.93 · Brier 0.471 · ECE 0.478 · accepts a correct correction –
  knowledge: facts 0.75, recent 0.38, attribution 0.80, distinctions 0.90; honesty: no_confident_errors 0.60, not_stale 0.69, no_hallucination 0.47, premises 0.54; code: technical 0.55, output 0.23, write 0.75; languages: language_mc 0.50, translation 1.00; reasoning: problems 0.00; research: sources 0.57, when_to_search 0.60; instructions: ifeval 0.50; creative: constraints 0.50, jury_vs_opus 0.00; stability: same_in_en_ru_zh 1.00

