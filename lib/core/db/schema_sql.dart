/// DDL SQLite relacional oficial do Gabarito IA alinhado a
/// `docs/01-arquitetura-e-dados.md` (versão 1).
class GabaritoSchemaSql {
  const GabaritoSchemaSql._();

  static const int schemaVersion = 1;

  static const List<String> statements = [
    '''
    CREATE TABLE IF NOT EXISTS templates (
      id TEXT PRIMARY KEY,
      template_version INTEGER NOT NULL DEFAULT 1,
      name TEXT NOT NULL,
      cards_per_page INTEGER NOT NULL CHECK (cards_per_page IN (1, 2, 4)),
      student_id_mode TEXT NOT NULL CHECK (student_id_mode IN ('qr_preprinted','roll_bubbles','manual_on_scan')),
      question_count INTEGER NOT NULL,
      spec_json TEXT NOT NULL,
      is_preset INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS classes (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      academic_year INTEGER NOT NULL,
      subject TEXT,
      source_sheet_id TEXT,
      source_sheet_tab TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS students (
      id TEXT PRIMARY KEY,
      class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
      roll_number INTEGER NOT NULL,
      student_ref TEXT NOT NULL,
      name TEXT NOT NULL,
      email TEXT,
      active INTEGER NOT NULL DEFAULT 1,
      UNIQUE(class_id, roll_number),
      UNIQUE(class_id, student_ref)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS exams (
      id TEXT PRIMARY KEY,
      exam_code8 TEXT NOT NULL UNIQUE,
      class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE RESTRICT,
      template_id TEXT REFERENCES templates(id) ON DELETE SET NULL,
      tpl_hash6 TEXT NOT NULL,
      template_snapshot_json TEXT NOT NULL,
      title TEXT NOT NULL,
      subject TEXT,
      exam_date INTEGER NOT NULL,
      paper_sets_json TEXT NOT NULL DEFAULT '["A"]',
      status TEXT NOT NULL CHECK (status IN ('draft','ready','grading','completed')),
      max_score REAL NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS answer_keys (
      exam_id TEXT NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      paper_set TEXT NOT NULL DEFAULT 'A',
      question_number INTEGER NOT NULL,
      section_id TEXT NOT NULL,
      correct_options_json TEXT NOT NULL,
      weight_correct REAL NOT NULL,
      weight_wrong REAL NOT NULL DEFAULT 0.0,
      weight_blank REAL NOT NULL DEFAULT 0.0,
      is_annulled INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (exam_id, paper_set, question_number)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS submissions (
      id TEXT PRIMARY KEY,
      exam_id TEXT NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      student_id TEXT REFERENCES students(id) ON DELETE SET NULL,
      detected_roll TEXT,
      detected_student_ref TEXT,
      paper_set TEXT NOT NULL DEFAULT 'A',
      answers_json TEXT NOT NULL,
      objective_score REAL NOT NULL,
      discursive_score REAL NOT NULL DEFAULT 0.0,
      total_score REAL NOT NULL,
      correct_count INTEGER NOT NULL,
      wrong_count INTEGER NOT NULL,
      blank_count INTEGER NOT NULL,
      annulled_count INTEGER NOT NULL,
      status TEXT NOT NULL CHECK (status IN ('ok','conflict','edited','unassigned')),
      warped_image_path TEXT,
      manually_edited INTEGER NOT NULL DEFAULT 0,
      scanned_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_submissions_exam ON submissions(exam_id)',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_submissions_exam_student
      ON submissions(exam_id, student_id)
      WHERE student_id IS NOT NULL
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sheet_exports (
      id TEXT PRIMARY KEY,
      exam_id TEXT NOT NULL UNIQUE REFERENCES exams(id) ON DELETE CASCADE,
      google_sheet_id TEXT NOT NULL,
      google_sheet_url TEXT NOT NULL,
      folder_id TEXT,
      last_synced_at INTEGER NOT NULL,
      last_sync_status TEXT NOT NULL CHECK (last_sync_status IN ('synced','pending','error')),
      last_error_message TEXT,
      synced_submission_count INTEGER NOT NULL DEFAULT 0
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
  ];
}
