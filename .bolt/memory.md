# Project memory

## Product intent & audience

- Quran memorization/learning platform (منصة تعليم/تحفيظ قرآن).
- User roles: teacher (معلم) and manager/admin (مدير); admin controls curriculum and student records, teacher runs circle (حلقة) and assessment (تسميع).
- Teacher flow: create/select حلقة → multi-select students (search by name or internal ID) → immediate recitation assessment.
- Curriculum (مقرر) is admin-only: per student, either surah range (from/to dropdowns) or juz' selection (buttons 1–30); teacher sees it read-only and cannot start recitation until it's set.
- Admin workflow success criterion: add student + set curriculum → later edit via the same form; teacher independently picks students via circle creation with no admin distribution step.

## Brand personality & voice

- UI language is Arabic; responses to the user remain in Arabic.
- Tone is functional and production-oriented; delivered as verifiable feature checklists with build status.

## Visual design & UX direction

- Vite + React (JSX), Tailwind CSS, Lucide React icons.
- Multi-select student picker: alphabetically sorted list, prominent search bar, live counters (selected/results), clear checkmarks, "في حلقتك" badge.
- Custom dropdown/select components extended in the stylesheet for elements like part-number buttons.
- RTL layout assumed for Arabic interface (unconfirmed).
- Read-only tabs (e.g., "طلاب هذا اليوم") preferred over hidden/disabled action buttons when functionality is removed.

## Decisions, constraints & rationale

- Student→teacher distribution removed permanently: DB-level distribution functions deleted (not just UI-hidden); day-of-سرد tab is read-only. Teacher selects own students via circle creation.
- Search works on partial names with Arabic normalization (ignores hamza variants, ة/ه, ى/ي, diacritics); applied in teacher picker and admin student list/archive.
- Edit-student form unified with add form: same curriculum picker (surah dropdowns or juz' buttons), pre-filled on open; edit updates the same record (no new record), preserves prior recitation history, and refreshes data platform-wide.
- Curriculum editing is enforced at the DB layer (write functions reject non-manager requests).
- Circle creation no longer drops students: DB fix re-links students to current teacher while preserving recitation records.
- Mushaf viewer removed; mushaf assets (~120MB) deleted from repo — must be re-acquired if needed.
- Follow `.bolt/prompt` global instructions (authoritative); not restated here.

## Open questions & assumptions

- RTL direction assumed, not confirmed in code.
- Student-facing views not yet explored.
- Exact curriculum storage schema (surah range vs juz' coexistence) not yet documented in detail.
- Whether permission texts in admin settings page need further review (was in progress when last work resumed).