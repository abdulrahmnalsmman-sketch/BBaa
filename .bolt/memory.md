# Project memory

## Product intent & audience

- Quran memorization/learning platform (منصة تعليم/تحفيظ قرآن).
- User roles: teacher (معلم) and manager/admin (مدير); admin controls curriculum, student records, and day-of-سرد participants; teacher runs circle (حلقة) and assessment (تسميع).
- Teacher flow: create/select حلقة → multi-select students → immediate recitation assessment.
- Curriculum (مقرر) is admin-only: per student, either surah range (from/to dropdowns) or juz' selection (buttons 1–30); teacher sees it read-only and cannot start recitation until it's set.
- Admin workflow success criterion: add student + set curriculum → later edit via the same form.

## Brand personality & voice

- UI language is Arabic; responses to the user remain in Arabic.
- Tone is functional and production-oriented; delivered as verifiable feature checklists with build status.

## Visual design & UX direction

- Vite + React (JSX), Tailwind CSS, Lucide React icons, `@/` alias.
- Multi-select student picker: alphabetically sorted list, prominent search bar, live counters (selected/results), clear checkmarks, "في حلقتك" badge.
- Custom dropdown/select components extended in the stylesheet for elements like part-number buttons.
- RTL layout assumed for Arabic interface (unconfirmed).
- Read-only tabs (e.g., "طلاب هذا اليوم") preferred over hidden/disabled action buttons when functionality is removed.

## Decisions, constraints & rationale

- Student→teacher distribution removed permanently: DB-level distribution functions deleted (not just UI-hidden); day-of-سرد tab is read-only. Teacher selects own students via circle creation.
- Search works on partial names with Arabic normalization (hamza variants, ة/ه, ى/ي, diacritics); applied in teacher picker and admin student list/archive.
- Edit-student form unified with add form: same curriculum picker, pre-filled; edits the same record, preserves prior recitation history, refreshes data platform-wide.
- Curriculum editing is enforced at the DB layer (write functions reject non-manager requests).
- Circle creation no longer drops students: DB fix re-links students to current teacher while preserving recitation records.
- Mushaf viewer removed; mushaf assets (~120MB) deleted from repo — must be re-acquired if needed.
- Command (4) model: admin adds students to the open سرد day with **no teacher assignment** (each student row has remove-from-day and read-only chosen-teacher name); teacher's circle-creation/student list shows only students added to the day, with search and "في حلقتك" badges. Students hidden from teachers until added to the day; removing a student keeps records/curriculum/history (link only removed).
- DB guards: teacher cannot select a student not added to the day — clear Arabic error message; `teacher_create_halqa` registers teacher in `session_teachers` so the day appears in teacher's dashboard.
- Admin "الطلاب" tab now functions as day-participant management: active-student list with instant search (name or ID), counters, "إضافة إلى اليوم" button.
- Follow `.bolt/prompt` global instructions (authoritative); not restated here.

## Open questions & assumptions

- RTL direction assumed, not confirmed in code.
- Student-facing views not yet explored.
- Exact curriculum storage schema (surah range vs juz' coexistence) not yet documented in detail.
- Whether permission texts in admin settings page need further review.
- What comes after command (4) — user drives next steps; unclear if more commands pending.