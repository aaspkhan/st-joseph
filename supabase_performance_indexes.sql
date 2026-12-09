-- ==============================================================================
-- SRM OD-Sync: High-Performance Production Indexes & Scalability Tuning
-- Designed specifically for 2,000+ Concurrent Students, Mentors & HOD
-- Run this in your Supabase Dashboard -> SQL Editor
-- ==============================================================================

-- 1. Accelerate OD Requests Queries (Student Lookups)
CREATE INDEX IF NOT EXISTS idx_od_requests_student_email 
  ON public.od_requests(student_email);

CREATE INDEX IF NOT EXISTS idx_od_requests_student_email_lower 
  ON public.od_requests(LOWER(student_email));

CREATE INDEX IF NOT EXISTS idx_od_requests_register_number 
  ON public.od_requests(register_number);

-- Composite Index: Delivers student's applied history ordered by date in < 1ms
CREATE INDEX IF NOT EXISTS idx_od_requests_student_perf 
  ON public.od_requests(student_email, created_at DESC);

-- 2. Accelerate Faculty Counselor Lookups (Mentor Queue)
CREATE INDEX IF NOT EXISTS idx_od_requests_mentor_email 
  ON public.od_requests(mentor_email);

CREATE INDEX IF NOT EXISTS idx_od_requests_mentor_email_lower 
  ON public.od_requests(LOWER(mentor_email));

-- Composite Index: Mentor dashboard filtered by status & newest date
CREATE INDEX IF NOT EXISTS idx_od_requests_mentor_queue 
  ON public.od_requests(mentor_email, status, created_at DESC);

-- 3. Accelerate HOD Department Overview & Filter Queries
CREATE INDEX IF NOT EXISTS idx_od_requests_status 
  ON public.od_requests(status);

CREATE INDEX IF NOT EXISTS idx_od_requests_created_at 
  ON public.od_requests(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_od_requests_status_created 
  ON public.od_requests(status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_od_requests_hod_queue 
  ON public.od_requests(department, status, created_at DESC);

-- 4. Accelerate Students Profile Table (Fast Login & Mentee Lookups)
CREATE INDEX IF NOT EXISTS idx_students_email_lower 
  ON public.students(LOWER(email));

CREATE INDEX IF NOT EXISTS idx_students_register_number 
  ON public.students(register_number);

CREATE INDEX IF NOT EXISTS idx_students_mentor_email 
  ON public.students(mentor_email);

CREATE INDEX IF NOT EXISTS idx_students_mentor_email_lower 
  ON public.students(LOWER(mentor_email));

CREATE INDEX IF NOT EXISTS idx_students_mentor_id 
  ON public.students(mentor_id);

CREATE INDEX IF NOT EXISTS idx_students_sec_batch 
  ON public.students(year, section, batch_number);

-- 5. Enable Replica Identity Full for Realtime updates (delivers complete row payloads)
ALTER TABLE public.od_requests REPLICA IDENTITY FULL;

-- 6. Ensure Department Constraint allows both 'CSE' and full name
DO $$
BEGIN
    ALTER TABLE public.od_requests DROP CONSTRAINT IF EXISTS check_od_requests_department_cse;
    ALTER TABLE public.od_requests ADD CONSTRAINT check_od_requests_department_cse 
      CHECK (department IN ('CSE', 'Computer Science & Engineering', 'Computer Science and Engineering'));

    ALTER TABLE public.students DROP CONSTRAINT IF EXISTS check_students_department_cse;
    ALTER TABLE public.students ADD CONSTRAINT check_students_department_cse 
      CHECK (department IN ('CSE', 'Computer Science & Engineering', 'Computer Science and Engineering'));
EXCEPTION
    WHEN OTHERS THEN NULL;
END $$;

-- 7. Update PostgreSQL Query Statistics for Instant Query Plan Optimization
ANALYZE public.od_requests;
ANALYZE public.students;
ANALYZE public.mentors;
