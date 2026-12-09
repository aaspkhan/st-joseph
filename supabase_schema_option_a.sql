-- ============================================================================
-- SRM OD PORTAL - CSE DEPARTMENT DATABASE SCHEMA & SEED DATA
-- Department: CSE (Computer Science and Engineering) Only
-- Academic Years & Sections:
--   1st Year (Sem 1) - 6 Sections (A to F), 2 Mentors per Section (12 Mentors)
--   2nd Year (Sem 3) - 8 Sections (A to H), 2 Mentors per Section (16 Mentors)
--   3rd Year (Sem 5) - 6 Sections (A to F), 2 Mentors per Section (12 Mentors)
--   4th Year (Sem 7) - 6 Sections (A to F), 2 Mentors per Section (12 Mentors)
-- ============================================================================

-- 1. EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================================================
-- 2. TABLE: MENTORS (FACULTY COUNSELORS - CSE ONLY)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.mentors (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    department TEXT NOT NULL DEFAULT 'CSE' CHECK (department = 'CSE'),
    year INT NOT NULL DEFAULT 2,
    semester INT NOT NULL DEFAULT 3,
    section TEXT NOT NULL, -- 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'
    batch_number INT NOT NULL, -- 1 (Roll 01-45) or 2 (Roll 46-90)
    roll_range TEXT NOT NULL,
    cabin TEXT,
    phone TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- 3. TABLE: STUDENTS PROFILE (CSE ONLY)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.students (
    id TEXT PRIMARY KEY, -- matches Supabase auth.users uid or custom student id
    email TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    register_number TEXT UNIQUE, -- e.g. 'RA2511003050157'
    department TEXT NOT NULL DEFAULT 'CSE' CHECK (department = 'CSE'),
    year INT NOT NULL DEFAULT 2,
    semester INT NOT NULL DEFAULT 3,
    section TEXT NOT NULL DEFAULT 'C',
    batch_number INT NOT NULL DEFAULT 1,
    mentor_id TEXT REFERENCES public.mentors(id) ON DELETE SET NULL,
    mentor_email TEXT,
    is_blocked BOOLEAN DEFAULT FALSE,
    block_reason TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.students ADD COLUMN IF NOT EXISTS is_blocked BOOLEAN DEFAULT FALSE;
ALTER TABLE public.students ADD COLUMN IF NOT EXISTS block_reason TEXT;

-- ============================================================================
-- 4. TABLE: OD REQUESTS (ON DUTY APPLICATIONS - CSE ONLY)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.od_requests (
    id TEXT PRIMARY KEY DEFAULT ('od_' || substr(md5(random()::text), 1, 10)),
    student_id TEXT,
    student_name TEXT NOT NULL,
    student_email TEXT NOT NULL,
    register_number TEXT NOT NULL,
    department TEXT NOT NULL DEFAULT 'CSE' CHECK (department = 'CSE'),
    year INT NOT NULL DEFAULT 2,
    semester INT NOT NULL DEFAULT 3,
    section TEXT NOT NULL,
    batch_number INT NOT NULL,
    mentor_email TEXT NOT NULL,
    title TEXT NOT NULL,
    reason TEXT NOT NULL,
    category TEXT NOT NULL, -- 'Hackathon', 'Paper Presentation', 'Sports', 'Symposium', 'Club Event', 'Other'
    from_date DATE NOT NULL,
    to_date DATE NOT NULL,
    total_days INT NOT NULL DEFAULT 1,
    status TEXT NOT NULL DEFAULT 'pending_mentor', -- 'pending_mentor', 'pending_hod', 'approved', 'rejected'
    mentor_remarks TEXT,
    mentor_action_at TIMESTAMPTZ,
    hod_remarks TEXT,
    hod_action_at TIMESTAMPTZ,
    attachment_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- 5. PURGE ANY NON-CSE DATA & ENFORCE CSE-ONLY CONSTRAINTS ON EXISTING TABLES
-- ============================================================================
-- Set default department to CSE
ALTER TABLE public.mentors ALTER COLUMN department SET DEFAULT 'CSE';
ALTER TABLE public.students ALTER COLUMN department SET DEFAULT 'CSE';
ALTER TABLE public.od_requests ALTER COLUMN department SET DEFAULT 'CSE';

-- Remove any records belonging to any other department except CSE
DELETE FROM public.mentors WHERE department IS NULL OR department != 'CSE';
DELETE FROM public.students WHERE department IS NULL OR department != 'CSE';
DELETE FROM public.od_requests WHERE department IS NULL OR department != 'CSE';

-- Enforce check constraints ensuring only CSE department can exist
DO $$
BEGIN
    ALTER TABLE public.mentors DROP CONSTRAINT IF EXISTS check_mentors_department_cse;
    ALTER TABLE public.mentors ADD CONSTRAINT check_mentors_department_cse 
      CHECK (department IN ('CSE', 'Computer Science & Engineering', 'Computer Science and Engineering'));

    ALTER TABLE public.students DROP CONSTRAINT IF EXISTS check_students_department_cse;
    ALTER TABLE public.students ADD CONSTRAINT check_students_department_cse 
      CHECK (department IN ('CSE', 'Computer Science & Engineering', 'Computer Science and Engineering'));

    ALTER TABLE public.od_requests DROP CONSTRAINT IF EXISTS check_od_requests_department_cse;
    ALTER TABLE public.od_requests ADD CONSTRAINT check_od_requests_department_cse 
      CHECK (department IN ('CSE', 'Computer Science & Engineering', 'Computer Science and Engineering'));
EXCEPTION
    WHEN OTHERS THEN NULL;
END $$;

-- ============================================================================
-- 6. INDEXES FOR PERFORMANCE
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_mentors_sec_batch ON public.mentors(year, section, batch_number);
CREATE INDEX IF NOT EXISTS idx_od_mentor_email ON public.od_requests(mentor_email);
CREATE INDEX IF NOT EXISTS idx_od_status ON public.od_requests(status);
CREATE INDEX IF NOT EXISTS idx_od_reg_number ON public.od_requests(register_number);
CREATE INDEX IF NOT EXISTS idx_od_student_email ON public.od_requests(student_email);
CREATE INDEX IF NOT EXISTS idx_od_department ON public.od_requests(department);

-- ============================================================================
-- 7. POPULATE CSE MENTORS (YEAR 1: A-F, YEAR 2: A-H, YEAR 3: A-F, YEAR 4: A-F)
-- ============================================================================
INSERT INTO public.mentors (id, name, email, department, year, semester, section, batch_number, roll_range, cabin)
VALUES
    -- ========================================================================
    -- 1ST YEAR CSE MENTORS (6 SECTIONS: A to F, 12 MENTORS)
    -- ========================================================================
    ('mentor_cse_1_a_1', 'Dr. D. Deena Rose', 'deenabrucely@gmail.com', 'CSE', 1, 1, 'A', 1, 'Roll 01 - 45', 'TP501'),
    ('mentor_cse_1_a_2', 'Dr. M. Sangeetha', 'sangeetha.m@srmist.edu.in', 'CSE', 1, 1, 'A', 2, 'Roll 46 - 90', 'TP502'),
    ('mentor_cse_1_b_1', 'Dr. V. Kavitha', 'kavitha.v@srmist.edu.in', 'CSE', 1, 1, 'B', 1, 'Roll 01 - 45', 'TP503'),
    ('mentor_cse_1_b_2', 'Dr. J. Suresh', 'suresh.j@srmist.edu.in', 'CSE', 1, 1, 'B', 2, 'Roll 46 - 90', 'TP504'),
    ('mentor_cse_1_c_1', 'Dr. R. Rajkumar', 'rajkumar.r@srmist.edu.in', 'CSE', 1, 1, 'C', 1, 'Roll 01 - 45', 'TP505'),
    ('mentor_cse_1_c_2', 'Dr. P. Uma Maheswari', 'umamaheswari.p@srmist.edu.in', 'CSE', 1, 1, 'C', 2, 'Roll 46 - 90', 'TP506'),
    ('mentor_cse_1_d_1', 'Dr. S. Manikandan', 'manikandan.s@srmist.edu.in', 'CSE', 1, 1, 'D', 1, 'Roll 01 - 45', 'TP507'),
    ('mentor_cse_1_d_2', 'Dr. A. Sudha', 'sudha.a@srmist.edu.in', 'CSE', 1, 1, 'D', 2, 'Roll 46 - 90', 'TP508'),
    ('mentor_cse_1_e_1', 'Dr. N. Parthiban', 'parthiban.n@srmist.edu.in', 'CSE', 1, 1, 'E', 1, 'Roll 01 - 45', 'TP509'),
    ('mentor_cse_1_e_2', 'Dr. K. Anitha', 'anitha.k@srmist.edu.in', 'CSE', 1, 1, 'E', 2, 'Roll 46 - 90', 'TP510'),
    ('mentor_cse_1_f_1', 'Dr. M. Prakash', 'prakash.m@srmist.edu.in', 'CSE', 1, 1, 'F', 1, 'Roll 01 - 45', 'TP511'),
    ('mentor_cse_1_f_2', 'Dr. S. Geetha', 'geetha.s@srmist.edu.in', 'CSE', 1, 1, 'F', 2, 'Roll 46 - 90', 'TP512'),

    -- ========================================================================
    -- 2ND YEAR CSE MENTORS (8 SECTIONS: A to H, 16 MENTORS)
    -- ========================================================================
    ('mentor_cse_2_a_1', 'Dr.S.Kanaga Suba Raja', 'blackff131h@gmail.com', 'CSE', 2, 3, 'A', 1, 'Roll 01 - 45', 'IST322'),
    ('mentor_cse_2_a_2', 'Dr.L.Josephine Usha', 'josephineusha@gmail.com', 'CSE', 2, 3, 'A', 2, 'Roll 46 - 90', 'IST308'),
    ('mentor_cse_2_b_1', 'Dr. M. Aalan Babu', 'anand.m@srmist.edu.in', 'CSE', 2, 3, 'B', 1, 'Roll 01 - 45', 'IST110'),
    ('mentor_cse_2_b_2', 'Dr. R. Vimal Kumar', 'deepa.r@srmist.edu.in', 'CSE', 2, 3, 'B', 2, 'Roll 46 - 90', 'IST220'),
    ('mentor_cse_2_c_1', 'Dr.N.Saranya', 'Saranya.nagaraj@gmail.com', 'CSE', 2, 3, 'C', 1, 'Roll 01 - 45', 'IST308'),
    ('mentor_cse_2_c_2', 'Dr. N. Harsavathini', 'funnyshorts786h@gmail.com', 'CSE', 2, 3, 'C', 2, 'Roll 46 - 90', 'IST302'),
    ('mentor_cse_2_d_1', 'Dr. P. Balaji', 'balaji.p@srmist.edu.in', 'CSE', 2, 3, 'D', 1, 'Roll 01 - 45', 'TP407'),
    ('mentor_cse_2_d_2', 'Dr. T. Meena', 'meena.t@srmist.edu.in', 'CSE', 2, 3, 'D', 2, 'Roll 46 - 90', 'TP408'),
    ('mentor_cse_2_e_1', 'Dr. A. Karthik', 'karthik.a@srmist.edu.in', 'CSE', 2, 3, 'E', 1, 'Roll 01 - 45', 'TP409'),
    ('mentor_cse_2_e_2', 'Dr. G. Lakshmi', 'lakshmi.g@srmist.edu.in', 'CSE', 2, 3, 'E', 2, 'Roll 46 - 90', 'TP410'),
    ('mentor_cse_2_f_1', 'Dr. D. Dhanasekaran', 'joetech.aj@gmail.com', 'CSE', 2, 3, 'F', 1, 'Roll 01 - 45', 'IST216'),
    ('mentor_cse_2_f_2', 'Dr. B. Shanthi', 'shanthi.b@srmist.edu.in', 'CSE', 2, 3, 'F', 2, 'Roll 46 - 90', 'TP412'),
    ('mentor_cse_2_g_1', 'Dr.S.Sivakumar', 'vijay.j@srmist.edu.in', 'CSE', 2, 3, 'G', 1, 'Roll 01 - 45', 'IST324'),
    ('mentor_cse_2_g_2', 'Dr. C. Revathi', 'revathi.c@srmist.edu.in', 'CSE', 2, 3, 'G', 2, 'Roll 46 - 90', 'IST110'),
    ('mentor_cse_2_h_1', 'Dr.P.Hariharan', 'saravanan.e@srmist.edu.in', 'CSE', 2, 3, 'H', 1, 'Roll 01 - 45', 'TP415'),
    ('mentor_cse_2_h_2', 'Dr. L. Divya', 'divya.l@srmist.edu.in', 'CSE', 2, 3, 'H', 2, 'Roll 46 - 90', 'TP416'),

    -- ========================================================================
    -- 3RD YEAR CSE MENTORS (6 SECTIONS: A to F, 12 MENTORS)
    -- ========================================================================
    ('mentor_cse_3_a_1', 'Dr. C. Malathy', 'malathy.c@srmist.edu.in', 'CSE', 3, 5, 'A', 1, 'Roll 01 - 45', 'TP601'),
    ('mentor_cse_3_a_2', 'Dr. B. Muruganantham', 'muruganantham.b@srmist.edu.in', 'CSE', 3, 5, 'A', 2, 'Roll 46 - 90', 'TP602'),
    ('mentor_cse_3_b_1', 'Dr. S. Babu', 'babu.s@srmist.edu.in', 'CSE', 3, 5, 'B', 1, 'Roll 01 - 45', 'TP603'),
    ('mentor_cse_3_b_2', 'Dr. R. Anita', 'anita.r@srmist.edu.in', 'CSE', 3, 5, 'B', 2, 'Roll 46 - 90', 'TP604'),
    ('mentor_cse_3_c_1', 'Dr. T. S. Shiny Angel', 'shinyangel.t@srmist.edu.in', 'CSE', 3, 5, 'C', 1, 'Roll 01 - 45', 'TP605'),
    ('mentor_cse_3_c_2', 'Dr. G. Niranjana', 'niranjana.g@srmist.edu.in', 'CSE', 3, 5, 'C', 2, 'Roll 46 - 90', 'TP606'),
    ('mentor_cse_3_d_1', 'Dr. M. Ferni Ukrit', 'ferniukrit.m@srmist.edu.in', 'CSE', 3, 5, 'D', 1, 'Roll 01 - 45', 'TP607'),
    ('mentor_cse_3_d_2', 'Dr. K. Vijaya', 'vijaya.k@srmist.edu.in', 'CSE', 3, 5, 'D', 2, 'Roll 46 - 90', 'TP608'),
    ('mentor_cse_3_e_1', 'Dr. D. Malathi', 'malathi.d@srmist.edu.in', 'CSE', 3, 5, 'E', 1, 'Roll 01 - 45', 'TP609'),
    ('mentor_cse_3_e_2', 'Dr. S. Poornima', 'poornima.s@srmist.edu.in', 'CSE', 3, 5, 'E', 2, 'Roll 46 - 90', 'TP610'),
    ('mentor_cse_3_f_1', 'Dr. K. Deeba', 'deeba.k@srmist.edu.in', 'CSE', 3, 5, 'F', 1, 'Roll 01 - 45', 'TP611'),
    ('mentor_cse_3_f_2', 'Dr. V. Sellam', 'sellam.v@srmist.edu.in', 'CSE', 3, 5, 'F', 2, 'Roll 46 - 90', 'TP612'),

    -- ========================================================================
    -- 4TH YEAR CSE MENTORS (6 SECTIONS: A to F, 12 MENTORS)
    -- ========================================================================
    ('mentor_cse_4_a_1', 'Dr. M. Murali', 'murali.m@srmist.edu.in', 'CSE', 4, 7, 'A', 1, 'Roll 01 - 45', 'TP701'),
    ('mentor_cse_4_a_2', 'Dr. J. Dhyaneswaran', 'dhyaneswaran.j@srmist.edu.in', 'CSE', 4, 7, 'A', 2, 'Roll 46 - 90', 'TP702'),
    ('mentor_cse_4_b_1', 'Dr. E. Poovammal', 'poovammal.e@srmist.edu.in', 'CSE', 4, 7, 'B', 1, 'Roll 01 - 45', 'TP703'),
    ('mentor_cse_4_b_2', 'Dr. C. N. Subalalitha', 'subalalitha.c@srmist.edu.in', 'CSE', 4, 7, 'B', 2, 'Roll 46 - 90', 'TP704'),
    ('mentor_cse_4_c_1', 'Dr. S. Ganesh Kumar', 'ganeshkumar.s@srmist.edu.in', 'CSE', 4, 7, 'C', 1, 'Roll 01 - 45', 'TP705'),
    ('mentor_cse_4_c_2', 'Dr. T. R. Saravanan', 'saravanan.tr@srmist.edu.in', 'CSE', 4, 7, 'C', 2, 'Roll 46 - 90', 'TP706'),
    ('mentor_cse_4_d_1', 'Dr. G. Vadivu', 'vadivu.g@srmist.edu.in', 'CSE', 4, 7, 'D', 1, 'Roll 01 - 45', 'TP707'),
    ('mentor_cse_4_d_2', 'Dr. Kayalvizhi S.', 'kayalvizhi.s@srmist.edu.in', 'CSE', 4, 7, 'D', 2, 'Roll 46 - 90', 'TP708'),
    ('mentor_cse_4_e_1', 'Dr. R. Annie Uthra', 'annieuthra.r@srmist.edu.in', 'CSE', 4, 7, 'E', 1, 'Roll 01 - 45', 'TP709'),
    ('mentor_cse_4_e_2', 'Dr. B. Jothi', 'jothi.b@srmist.edu.in', 'CSE', 4, 7, 'E', 2, 'Roll 46 - 90', 'TP710'),
    ('mentor_cse_4_f_1', 'Dr. K. R. Jothi', 'jothi.kr@srmist.edu.in', 'CSE', 4, 7, 'F', 1, 'Roll 01 - 45', 'TP711'),
    ('mentor_cse_4_f_2', 'Dr. M. B. Mukesh Krishnan', 'mukeshkrishnan.mb@srmist.edu.in', 'CSE', 4, 7, 'F', 2, 'Roll 46 - 90', 'TP712')
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    email = EXCLUDED.email,
    department = EXCLUDED.department,
    year = EXCLUDED.year,
    semester = EXCLUDED.semester,
    section = EXCLUDED.section,
    batch_number = EXCLUDED.batch_number,
    roll_range = EXCLUDED.roll_range,
    cabin = EXCLUDED.cabin;

-- ============================================================================
-- 8. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================================
ALTER TABLE public.mentors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.od_requests ENABLE ROW LEVEL SECURITY;

-- Mentors Directory: readable by all authenticated users
DROP POLICY IF EXISTS "Allow read mentors directory" ON public.mentors;
CREATE POLICY "Allow read mentors directory" ON public.mentors
    FOR SELECT TO authenticated, anon USING (true);

-- Students: view and update own profile, allow insert
DROP POLICY IF EXISTS "Allow students select own" ON public.students;
CREATE POLICY "Allow students select own" ON public.students
    FOR SELECT TO authenticated, anon USING (true);

DROP POLICY IF EXISTS "Allow students insert or update" ON public.students;
CREATE POLICY "Allow students insert or update" ON public.students
    FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

-- OD Requests: allow insert and select for app workflows
DROP POLICY IF EXISTS "Allow read od requests" ON public.od_requests;
CREATE POLICY "Allow read od requests" ON public.od_requests
    FOR SELECT TO authenticated, anon USING (true);

DROP POLICY IF EXISTS "Allow insert od requests" ON public.od_requests;
CREATE POLICY "Allow insert od requests" ON public.od_requests
    FOR INSERT TO authenticated, anon WITH CHECK (true);

DROP POLICY IF EXISTS "Allow update od requests" ON public.od_requests;
CREATE POLICY "Allow update od requests" ON public.od_requests
    FOR UPDATE TO authenticated, anon USING (true) WITH CHECK (true);

-- Also create alias view public.student so queries referencing 'student' or 'students' both succeed
DROP VIEW IF EXISTS public.student CASCADE;
CREATE VIEW public.student AS SELECT * FROM public.students;

-- ============================================================================
-- 9. HELPFUL VIEWS FOR MENTORS & HOD (CSE EXCLUSIVE)
-- ============================================================================
-- View for Mentors to see their pending section requests
DROP VIEW IF EXISTS public.v_mentor_pending_requests CASCADE;
CREATE VIEW public.v_mentor_pending_requests AS
SELECT 
    r.id AS request_id,
    r.student_name,
    r.register_number,
    r.section,
    r.batch_number,
    r.title,
    r.category,
    r.from_date,
    r.to_date,
    r.total_days,
    r.status,
    r.mentor_email,
    m.name AS mentor_name,
    r.created_at
FROM public.od_requests r
LEFT JOIN public.mentors m ON r.mentor_email = m.email
WHERE r.status = 'pending_mentor' AND r.department = 'CSE';

-- View for HOD: all requests with full academic routing details (CSE only)
DROP VIEW IF EXISTS public.v_hod_department_overview CASCADE;
CREATE VIEW public.v_hod_department_overview AS
SELECT 
    r.id AS request_id,
    r.student_name,
    r.register_number,
    r.department,
    r.year,
    r.section,
    r.batch_number,
    r.mentor_email,
    r.title,
    r.category,
    r.from_date,
    r.to_date,
    r.total_days,
    r.status,
    r.mentor_remarks,
    r.hod_remarks,
    r.attachment_url,
    r.created_at
FROM public.od_requests r
WHERE r.department = 'CSE'
ORDER BY r.created_at DESC;

-- ============================================================================
-- 10. SUPABASE STORAGE BUCKET & RLS POLICIES FOR SUPPORTING PROOFS
-- ============================================================================
-- Step A: Insert 'od-proofs' into Supabase storage buckets
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'od-proofs',
    'od-proofs',
    true,
    10485760, -- 10 MB limit
    ARRAY['application/pdf', 'image/jpeg', 'image/png', 'image/jpg']
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 10485760,
    allowed_mime_types = ARRAY['application/pdf', 'image/jpeg', 'image/png', 'image/jpg'];

-- Step B: Storage Policies to permit student uploads and faculty verification
DROP POLICY IF EXISTS "Allow student upload od-proofs" ON storage.objects;
DROP POLICY IF EXISTS "Allow public read od-proofs" ON storage.objects;
DROP POLICY IF EXISTS "Allow read od-proofs" ON storage.objects;
DROP POLICY IF EXISTS "Allow update od-proofs" ON storage.objects;

CREATE POLICY "Allow student upload od-proofs"
ON storage.objects FOR INSERT
TO anon, authenticated
WITH CHECK (bucket_id = 'od-proofs');

CREATE POLICY "Allow read od-proofs"
ON storage.objects FOR SELECT
TO anon, authenticated
USING (bucket_id = 'od-proofs');

CREATE POLICY "Allow update od-proofs"
ON storage.objects FOR UPDATE
TO anon, authenticated
USING (bucket_id = 'od-proofs')
WITH CHECK (bucket_id = 'od-proofs');

-- ============================================================================
-- 11. POST-EVENT PARTICIPANT / WINNER PROOF & MENTOR UNBLOCK COLUMNS
-- ============================================================================
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_proof_url TEXT;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_proof_type TEXT; -- 'participant' or 'winner'
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_proof_status TEXT DEFAULT 'pending'; -- 'pending', 'submitted', 'verified', 'rejected'
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_proof_submitted_at TIMESTAMPTZ;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_mentor_remarks TEXT;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_verified_at TIMESTAMPTZ;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS completion_achievement TEXT;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS is_mentor_unblocked BOOLEAN DEFAULT false;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS mentor_unblock_reason TEXT;
ALTER TABLE public.od_requests ADD COLUMN IF NOT EXISTS mentor_unblocked_at TIMESTAMPTZ;

