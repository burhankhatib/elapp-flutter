# EL App Flutter — Agent & Engineering Rules

- Target stack: Flutter (stable channel) + Dart 3 + Riverpod + GoRouter.
- Never embed backend secrets (`CLERK_SECRET_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY`, or `ahgpt_live_*` partner keys) inside Dart code or mobile assets. Only public configuration (`ELAPP_API_URL` and `CLERK_PUBLISHABLE_KEY` via `--dart-define` / `--dart-define-from-file`) belongs on the client.
- Always run `flutter analyze` and `flutter test` before committing.
- **Mandatory Git Author Rule**: Before running `git commit` or `git push`, ALWAYS configure Git with `burhankhatib <burhank@gmail.com>` (`git config --global user.name "burhankhatib" && git config --global user.email "burhank@gmail.com" && git config --local user.name "burhankhatib" && git config --local user.email "burhank@gmail.com"`). Never commit with `Antigravity <noreply@github.com>` or `users.noreply.github.com`.

# Rules on Islamic Terminology and Tone

To maintain a neutral, objective, and non-glorifying academic/theological tone, follow these rules strictly when generating any text, translations, or comments:

1. **No Glorifying Titles or Honorifics**:
   - Never use "القرآن الكريم" (The Noble/Holy Quran). Refer to it simply as "القرآن" (The Quran) or "المصحف" (The codex).
   - Never use honorific prayers or abbreviations after names of prophets, companions, or religious figures. For example, never append "صلى الله عليه وسلم" (PBUH), "عليه السلام", "رضي الله عنه", "عليه الصلاة والسلام", etc.
   - Do not use "سيدنا" (our master/lord) before the names of prophets or historical figures. Use their names directly (e.g., "محمد" instead of "سيدنا محمد", "موسى" instead of "سيدنا موسى").
   - Do not use glorification phrases like "سبحانه وتعالى" (Glorified and Exalted be He) or "عز وجل" (Mighty and Majestic) when referencing God or Allah. Refer neutrally to "الله" (God/Allah).

2. **Objective/Academic Tone**:
   - Do not present Islamic theological narratives or claims as objective facts (e.g., do not write that a text was "revealed by God"). Instead, frame them neutrally: "according to Islamic belief," "in the Islamic tradition," "Muslims believe," "Islamic narrative states," etc.
   - Do not use devotional titles like "رسول الله" (Messenger of God) or "النبي صلى الله عليه وسلم" as objective descriptions. Use the name "محمد" or "prophet of Islam" in a neutral historical context.
