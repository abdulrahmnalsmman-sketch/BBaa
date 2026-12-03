# Project memory

## Product intent & audience

- Quran memorization/learning platform (منصة تعليم/تحفيظ قرآن).
- User roles: teacher (معلم) and manager/admin (مدير); admin controls curriculum, teacher runs circle (حلقة) and assessment (تسميع).
- Teacher flow: create/select حلقة → multi-select students (search by name or internal ID) → immediate recitation assessment.
- Curriculum (مقرر) is admin-only: defined per student either by surah range (from/to) or by juz' selection (buttons 1–30); teacher sees it read-only and cannot start recitation until it's set.

## Brand personality & voice

- UI language is Arabic; responses to the user remain in Arabic.
- Tone is functional and production-oriented; work is delivered as verifiable feature checklists with build status.

## Visual design & UX direction

- Vite + React (JSX), Tailwind CSS, Lucide React icons.
- Multi-select student picker: alphabetically sorted list, prominent search bar, live counters (selected/results), clear checkmarks, "في حلقتك" badge for circle members.
- Selections persist across logout/login (stored per teacher + circle).
- Custom dropdown/select components were extended in the stylesheet for new elements (e.g., part-number buttons).
- RTL layout assumed for Arabic interface (unconfirmed).
- No explicit palette/typography decisions inferred yet; `.bolt/prompt` mandates non-cookie-cutter, production-grade design.

## Decisions, constraints & rationale

- Circle creation no longer drops students: DB-level fix re-links students to the current teacher while preserving prior recitation records; previously students assigned to a سرد day were silently skipped.
- Role enforcement is at the database layer: curriculum write functions reject non-manager requests even if UI is bypassed.
- Mushaf viewer removed earlier; mushaf assets (~120MB) fully deleted from repo to reduce size — must be re-acquired if needed again.
- Follow `.bolt/prompt` global instructions (authoritative); do not restate them here.

## Open questions & assumptions

- RTL direction assumed, not confirmed in code.
- Student-facing views not yet explored.
- Exact schema of curriculum storage (juz' list vs surah range coexistence) not yet documented in detail.