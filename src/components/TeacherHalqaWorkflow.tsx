import { useCallback, useEffect, useState } from 'react';
import { ChevronLeft, Users, BookOpen, CheckCircle2, ChevronRight } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import type { QuranSurah, Student, YawmSession } from '@/types';
import { RecitationEntryForm } from '@/components/RecitationEntryForm';

type Notice = { type: 'success' | 'error'; text: string } | null;
type AttendanceStatus = 'present' | 'absent';
type Stage = 'attendance' | 'recitation';

export function TeacherHalqaWorkflow({
  session, teacherId, onBack, setNotice,
}: {
  session: YawmSession;
  teacherId: string;
  onBack: () => void;
  setNotice: (n: Notice) => void;
}) {
  const [students, setStudents] = useState<Pick<Student, 'id' | 'name'>[]>([]);
  const [attendance, setAttendance] = useState<Record<string, AttendanceStatus>>({});
  const [savingAttendance, setSavingAttendance] = useState(false);
  const [surahs, setSurahs] = useState<QuranSurah[]>([]);
  const [stage, setStage] = useState<Stage>('attendance');
  const [fromSurah, setFromSurah] = useState('');
  const [toSurah, setToSurah] = useState('');
  const [curriculumName, setCurriculumName] = useState<string | null>('');
  const [currentIndex, setCurrentIndex] = useState(0);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    const { data: currentSession } = await supabase
      .from('yawm_sessions')
      .select('status, archived_at')
      .eq('id', session.id)
      .maybeSingle();
    if (!currentSession || currentSession.archived_at != null || currentSession.status !== 'open') {
      setNotice({ type: 'error', text: 'هذا اليوم لم يعد متاحًا أو تم إلغاؤه.' });
      onBack();
      return;
    }
    const [{ data: rosterRows, error: rosterError }, { data: attRows }, { data: surahRows }] = await Promise.all([
      supabase
        .from('session_student_assignments')
        .select('student_id, students(id, name)')
        .eq('session_id', session.id)
        .eq('teacher_id', teacherId),
      supabase.from('attendance_records').select('student_id, status').eq('session_id', session.id).eq('teacher_id', teacherId),
      supabase.from('quran_surahs').select('*').order('surah_number'),
    ]);
    if (rosterError) setNotice({ type: 'error', text: 'تعذر تحميل طلاب الحلقة.' });

    const roster = ((rosterRows ?? []) as unknown as { students: Pick<Student, 'id' | 'name'> | null }[])
      .map((r) => r.students)
      .filter((s): s is Pick<Student, 'id' | 'name'> => Boolean(s))
      .sort((a, b) => a.name.localeCompare(b.name, 'ar'));
    setStudents(roster);
    setSurahs((surahRows ?? []) as QuranSurah[]);

    const map: Record<string, AttendanceStatus> = {};
    roster.forEach((student) => { map[student.id] = 'present'; });
    ((attRows ?? []) as { student_id: string; status: string }[]).forEach((r) => {
      if (r.status === 'present' || r.status === 'absent') map[r.student_id] = r.status as AttendanceStatus;
    });
    setAttendance(map);

    setLoading(false);
  }, [session.id, teacherId, setNotice, onBack]);

  useEffect(() => { void load(); }, [load]);

  const markAttendance = (studentId: string, status: AttendanceStatus) => {
    setAttendance((prev) => ({ ...prev, [studentId]: status }));
  };

  const saveAttendance = async () => {
    if (!students.every((student) => attendance[student.id])) {
      setNotice({ type: 'error', text: 'حدد حالة الحضور لكل طالب.' });
      return;
    }
    setSavingAttendance(true);
    const { error } = await supabase.rpc('teacher_save_attendance_batch', {
      p_session_id: session.id,
      p_attendance: attendance,
    });
    setSavingAttendance(false);
    if (error) {
      setNotice({ type: 'error', text: 'تعذر حفظ الحضور. تأكد أنك معلم الحلقة ثم حاول مرة أخرى.' });
      return;
    }
    setNotice({ type: 'success', text: 'تم حفظ الحضور.' });
    setStage('recitation');
    setCurrentIndex(0);
  };

  const presentStudents = students.filter((s) => attendance[s.id] === 'present');
  const allMarked = students.length > 0 && students.every((s) => attendance[s.id]);
  const current = presentStudents[currentIndex];

  useEffect(() => {
    if (!current || surahs.length === 0) return;
    setFromSurah('');
    setToSurah('');
    setCurriculumName('');
    void (async () => {
      const { data, error } = await supabase
        .from('student_curricula')
        .select('id, name, created_at, student_curriculum_items(surah_id, sort_order, item_type)')
        .eq('student_id', current.id)
        .eq('is_active', true)
        .order('created_at', { ascending: false })
        .limit(1);
      if (error) {
        setNotice({ type: 'error', text: 'تعذر تحميل مقرر الطالب.' });
        return;
      }
      const curriculum = ((data ?? [])[0] as unknown as {
        name: string;
        student_curriculum_items: { surah_id: string | null; sort_order: number; item_type: string }[];
      } | undefined);
      const items = (curriculum?.student_curriculum_items ?? [])
        .filter((item) => (item.item_type === 'surah' || item.item_type === 'ayah_range' || item.item_type === 'page_range') && item.surah_id)
        .sort((a, b) => a.sort_order - b.sort_order);
      setCurriculumName(curriculum?.name ?? '');
      if (items.length > 0 && items[0].surah_id && items[items.length - 1].surah_id) {
        setFromSurah(items[0].surah_id);
        setToSurah(items[items.length - 1].surah_id!);
      }
    })();
  }, [current, surahs, setNotice]);

  const fromNumber = surahs.find((s) => s.id === fromSurah)?.surah_number ?? 1;
  const toNumber = surahs.find((s) => s.id === toSurah)?.surah_number ?? 114;
  const rangeValid = fromSurah && toSurah && fromNumber <= toNumber;

  if (loading) return <div className="empty-state">جارٍ تحميل الحلقة...</div>;

  return (
    <>
      <section className="teacher-mobile-header">
        <div>
          <div className="eyebrow"><span className="eyebrow-dot" /> واجهة المعلم</div>
          <h1>{session.name}</h1>
          <p>{students.length} طالب · {presentStudents.length} حاضر</p>
        </div>
        <button className="secondary-button" onClick={onBack}><ChevronLeft size={17} /> الأيام</button>
      </section>

      <div className="halqa-steps">
        <button className={`halqa-step ${stage === 'attendance' ? 'active' : ''}`} onClick={() => setStage('attendance')}>
          <Users size={15} /> الحضور
        </button>
        <button
          className={`halqa-step ${stage === 'recitation' ? 'active' : ''}`}
          disabled={!allMarked}
          onClick={() => { setCurrentIndex(0); setStage('recitation'); }}
        >
          <BookOpen size={15} /> التسميع
        </button>
      </div>

      {stage === 'attendance' && (
        <div className="panel-card attendance-panel">
          <div className="panel-heading">
            <div><h2>قائمة الحضور</h2><p>حدد حالة كل طالب ثم انتقل للتسميع</p></div>
          </div>
          {students.length === 0 && <div className="empty-state">لا يوجد طلاب في حلققتك. حدد طلابك من قائمة الطلاب أولاً.</div>}
          <div className="attendance-list">
            {students.map((s) => {
              const status = attendance[s.id];
              return (
                <div className="attendance-row" key={s.id}>
                  <strong>{s.name}</strong>
                  <div className="attendance-choices">
                    <select className={`attendance-select ${status}`} value={status ?? 'present'} onChange={(event) => markAttendance(s.id, event.target.value as AttendanceStatus)}>
                      <option value="present">حاضر</option>
                      <option value="absent">غائب</option>
                    </select>
                  </div>
                </div>
              );
            })}
          </div>
          <div className="recitation-footer">
            <span>{allMarked ? 'تم تسجيل حضور الجميع.' : 'سجّل حضور كل الطلاب للمتابعة.'}</span>
            <button className="primary-button" disabled={!allMarked || savingAttendance} onClick={() => void saveAttendance()}>
              {savingAttendance ? 'جارٍ حفظ الحضور...' : 'متابعة للتسميع'}
            </button>
          </div>
        </div>
      )}

      {stage === 'recitation' && (
        <>
          <div className="panel-card curriculum-day-panel" style={{ marginBottom: '14px' }}>
            <div className="panel-heading">
              <div><h2>المقرر المعتمد</h2><p>يحدده مدير النظام ولا يمكن تغييره من واجهة المعلم</p></div>
            </div>
            <div className="curriculum-day-list">
              <div className="curriculum-day-row">
                <div className="curriculum-readonly-field"><span>من سورة</span><strong>{surahs.find((s) => s.id === fromSurah)?.name || 'غير محدد'}</strong></div>
                <div className="curriculum-readonly-field"><span>إلى سورة</span><strong>{surahs.find((s) => s.id === toSurah)?.name || 'غير محدد'}</strong></div>
              </div>
              <p className="curriculum-readonly-note">{curriculumName || (fromSurah ? 'المقرر الأصلي للطالب' : 'لم يحدد المدير مقررًا لهذا الطالب بعد.')}</p>
            </div>
          </div>

          <div className="recitation-footer" style={{ marginTop: 0, marginBottom: '14px' }}>
            <span>المقرر المعتمد جاهز لبدء تسميع الطالب الحالي</span>
          </div>

          {presentStudents.length > 0 && (
            <div className="student-nav-bar">
              {presentStudents.map((s, i) => (
                <button
                  key={s.id}
                  className={`student-nav-pill ${i === currentIndex ? 'active' : ''}`}
                  onClick={() => setCurrentIndex(i)}
                >
                  {s.name}
                </button>
              ))}
            </div>
          )}

          <div className="panel-card recitation-panel teacher-recitation-shell">
            {current && (
              <div className="teacher-current-student">
                <div className="teacher-current-avatar">{current.name.charAt(0)}</div>
                <div><span>الطالب الحالي</span><strong>{current.name}</strong><small>الحلقة: {session.name}</small></div>
                <span className="teacher-student-count">{currentIndex + 1} / {presentStudents.length}</span>
              </div>
            )}
            {!current && (
              <div className="empty-state">
                <CheckCircle2 size={20} />
                {presentStudents.length === 0 ? ' لا يوجد طلاب حاضرون للتسميع.' : ' تم تسميع جميع الطلاب الحاضرين.'}
              </div>
            )}
            {current && rangeValid && (
              <>
                <div className="recitation-progress">
                  <span>الطالب {currentIndex + 1} من {presentStudents.length}</span>
                  <div className="progress-track"><span style={{ width: `${((currentIndex + 1) / presentStudents.length) * 100}%` }} /></div>
                </div>
                <RecitationEntryForm
                  key={current.id}
                  sessionId={session.id}
                  studentId={current.id}
                  studentName={current.name}
                  surahs={surahs}
                  fromSurahId={fromSurah}
                  toSurahId={toSurah}
                  setNotice={setNotice}
                  onStudentComplete={() => {
                    if (currentIndex < presentStudents.length - 1) {
                      setCurrentIndex((i) => i + 1);
                    } else {
                      setNotice({ type: 'success', text: 'تم تسميع جميع الطلاب الحاضرين.' });
                    }
                  }}
                />
                <div className="student-nav-buttons">
                  <button
                    className="secondary-button"
                    disabled={currentIndex === 0}
                    onClick={() => setCurrentIndex((i) => Math.max(0, i - 1))}
                  >
                    <ChevronRight size={16} /> الطالب السابق
                  </button>
                  <button
                    className="primary-button"
                    disabled={currentIndex >= presentStudents.length - 1}
                    onClick={() => setCurrentIndex((i) => i + 1)}
                  >
                    الطالب التالي <ChevronLeft size={16} />
                  </button>
                </div>
              </>
            )}
            {current && !rangeValid && (
              <div className="empty-state">لا يمكن بدء التسميع قبل أن يحدد مدير النظام مقرر هذا الطالب.</div>
            )}
          </div>
        </>
      )}
    </>
  );
}
