-- ============================================================================
-- FamCare - Sổ Sức Khỏe Gia Đình
-- Schema Supabase (Postgres) - Tuần 1 MVP
-- Chạy trong Supabase Dashboard > SQL Editor > New query, dán toàn bộ file
-- và bấm Run. Không chứa key hay thông tin đăng nhập thật.
--
-- Phạm vi: chỉ 7 tính năng P0 của MVP
--   1. Hồ sơ gia đình (families, family_members)
--   2. Upload PDF kết quả xét nghiệm (lab_results + Storage bucket lab-results)
--   3. AI trích xuất chỉ số + giải thích tiếng Việt (lab_indicators)
--   4. Biểu đồ xu hướng (đọc từ lab_indicators theo member_id + thời gian)
--   5. Nhắc thuốc / tái khám (medications, reminders)
--   6. Chia sẻ trong gia đình (family_members.user_id + RLS theo family_id)
--   7. Đăng nhập bằng email (Supabase Auth, bảng auth.users có sẵn)
-- Ngoài phạm vi (không làm ở MVP): chẩn đoán, chat bác sĩ, đặt lịch khám.
-- ============================================================================

-- Cần extension để tạo UUID ngẫu nhiên (Supabase thường đã bật sẵn).
create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Hàm cập nhật updated_at tự động
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ============================================================================
-- 1. families: Hồ sơ gia đình
--    Một gia đình = một nhóm người cùng chia sẻ hồ sơ sức khỏe.
--    created_by là người con quản lý chính (25-35 tuổi, người trả tiền).
-- ============================================================================
create table if not exists public.families (
  id uuid primary key default gen_random_uuid(),
  name text not null,                       -- ví dụ: "Gia đình Nguyễn"
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.families is 'Hồ sơ gia đình: nhóm người cùng chia sẻ hồ sơ sức khỏe.';
create trigger families_set_updated_at
  before update on public.families
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 2. family_members: Thành viên trong gia đình
--    Bố / mẹ là người được hưởng lợi, có thể chưa có tài khoản (user_id null
--    cho tới khi họ đăng nhập lần đầu). relationship: father, mother, self,
--    spouse, child, other.
-- ============================================================================
create table if not exists public.family_members (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  name text not null,                       -- tên hiển thị, ví dụ: "Bố", "Mẹ"
  relationship text not null default 'other',
  birth_year int,
  is_patient boolean not null default true, -- true = người được theo dõi sức khỏe
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.family_members is 'Thành viên trong gia đình, kể cả người chưa có tài khoản (user_id null).';
create index if not exists family_members_family_id_idx on public.family_members (family_id);
create index if not exists family_members_user_id_idx on public.family_members (user_id);
create trigger family_members_set_updated_at
  before update on public.family_members
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 3. lab_results: Kết quả xét nghiệm đã upload
--    Mỗi dòng = 1 file PDF / ảnh kết quả của 1 thành viên.
--    file_path là đường dẫn trong Storage bucket "lab-results" (private).
--    status: pending (vừa upload) -> processing (AI đang trích xuất)
--            -> ready (đã có chỉ số, chờ người dùng xác nhận) -> verified
--            (người dùng đã xác nhận và lưu). AI bắt buộc trả JSON theo
--            schema và người dùng xác nhận trước khi lưu (theo PRD mục 9).
-- ============================================================================
create table if not exists public.lab_results (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.family_members (id) on delete cascade,
  file_path text not null,                  -- ví dụ: "family-uuid/2026-12-04-ket-qua.pdf"
  file_name text not null,
  lab_date date,                            -- ngày xét nghiệm ghi trên phiếu
  status text not null default 'pending'
    check (status in ('pending', 'processing', 'ready', 'verified')),
  ai_summary text,                          -- tóm tắt tiếng Việt do AI tạo (chưa xác nhận)
  uploaded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.lab_results is 'Kết quả xét nghiệm đã upload (PDF/ảnh), chờ AI trích xuất rồi người dùng xác nhận.';
create index if not exists lab_results_family_id_idx on public.lab_results (family_id);
create index if not exists lab_results_member_id_idx on public.lab_results (member_id);
create trigger lab_results_set_updated_at
  before update on public.lab_results
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 4. lab_indicators: Từng chỉ số trong một kết quả xét nghiệm
--    Ví dụ: đường huyết, HbA1c, cholesterol, chức năng gan/thận...
--    explanation_vi là đoạn giải thích tiếng Việt dễ hiểu do AI tạo.
--    Biểu đồ xu hướng đọc từ bảng này: cùng indicator_name của cùng
--    member_id qua nhiều lab_date khác nhau.
-- ============================================================================
create table if not exists public.lab_indicators (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  lab_result_id uuid not null references public.lab_results (id) on delete cascade,
  member_id uuid not null references public.family_members (id) on delete cascade,
  indicator_name text not null,             -- ví dụ: "Đường huyết lúc đói"
  value_numeric numeric,                    -- giá trị số, null nếu chỉ số là chữ
  value_text text,                          -- giá trị dạng chữ nếu không phải số
  unit text,                                -- ví dụ: "mg/dL", "mmol/L"
  reference_range text,                     -- khoảng bình thường, ví dụ: "70-99 mg/dL"
  is_abnormal boolean not null default false,
  explanation_vi text,                      -- giải thích tiếng Việt dễ hiểu
  created_at timestamptz not null default now()
);
comment on table public.lab_indicators is 'Từng chỉ số xét nghiệm đã trích xuất + giải thích tiếng Việt; nguồn dữ liệu cho biểu đồ xu hướng.';
create index if not exists lab_indicators_lab_result_id_idx on public.lab_indicators (lab_result_id);
create index if not exists lab_indicators_member_idx on public.lab_indicators (member_id, indicator_name, created_at);

-- ============================================================================
-- 5. medications: Thuốc đang dùng của từng thành viên
-- ============================================================================
create table if not exists public.medications (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.family_members (id) on delete cascade,
  name text not null,                       -- tên thuốc
  dosage text,                              -- liều dùng, ví dụ: "1 viên 500mg"
  frequency text,                           -- tần suất, ví dụ: "2 lần/ngày sau ăn"
  start_date date,
  end_date date,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.medications is 'Thuốc đang dùng của từng thành viên, dùng cho nhắc thuốc.';
create index if not exists medications_family_id_idx on public.medications (family_id);
create index if not exists medications_member_id_idx on public.medications (member_id);
create trigger medications_set_updated_at
  before update on public.medications
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 6. reminders: Nhắc thuốc / tái khám
--    type: medication (nhắc uống thuốc) hoặc reexam (nhắc tái khám).
--    repeat_rule: daily, weekly, once... (MVP chỉ cần daily + once).
--    remind_at là thời điểm nhắc tiếp theo.
-- ============================================================================
create table if not exists public.reminders (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.family_members (id) on delete cascade,
  medication_id uuid references public.medications (id) on delete set null,
  type text not null check (type in ('medication', 'reexam')),
  title text not null,                      -- ví dụ: "Uống thuốc huyết áp", "Tái khám tiểu đường"
  remind_at timestamptz not null,
  repeat_rule text not null default 'once' check (repeat_rule in ('once', 'daily', 'weekly')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.reminders is 'Nhắc thuốc / tái khám cho từng thành viên.';
create index if not exists reminders_family_id_idx on public.reminders (family_id);
create index if not exists reminders_due_idx on public.reminders (remind_at) where is_active;
create trigger reminders_set_updated_at
  before update on public.reminders
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Hàm kiểm tra quyền: user hiện tại có thuộc gia đình này không?
-- Dùng chung cho mọi policy RLS bên dưới. Một user được xem là thành viên
-- khi họ là người tạo gia đình, hoặc có dòng trong family_members.
-- ---------------------------------------------------------------------------
create or replace function public.is_family_member(p_family_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.families f
    where f.id = p_family_id and f.created_by = auth.uid()
  ) or exists (
    select 1 from public.family_members m
    where m.family_id = p_family_id and m.user_id = auth.uid()
  );
$$;


-- ============================================================================
-- ROW LEVEL SECURITY (RLS)
-- Nguyên tắc: một user chỉ thấy dữ liệu của gia đình mà họ tạo hoặc là
-- thành viên. Không có policy nào cho phép đọc chéo giữa các gia đình.
-- Lưu ý: phải bật RLS thì policy mới có tác dụng. Supabase Auth dùng
-- auth.uid() = id của user đang đăng nhập (bảng auth.users).
-- ============================================================================
alter table public.families enable row level security;
alter table public.family_members enable row level security;
alter table public.lab_results enable row level security;
alter table public.lab_indicators enable row level security;
alter table public.medications enable row level security;
alter table public.reminders enable row level security;

-- families: chỉ người tạo hoặc thành viên mới đọc/sửa; chỉ người tạo mới xóa.
create policy "families_select" on public.families
  for select using (created_by = auth.uid() or public.is_family_member(id));
create policy "families_insert" on public.families
  for insert with check (created_by = auth.uid());
create policy "families_update" on public.families
  for update using (public.is_family_member(id));
create policy "families_delete" on public.families
  for delete using (created_by = auth.uid());

-- family_members: thành viên trong gia đình được đọc/sửa; thêm thành viên
-- mới chỉ khi user đã thuộc gia đình đó.
create policy "family_members_select" on public.family_members
  for select using (public.is_family_member(family_id));
create policy "family_members_insert" on public.family_members
  for insert with check (public.is_family_member(family_id));
create policy "family_members_update" on public.family_members
  for update using (public.is_family_member(family_id));
create policy "family_members_delete" on public.family_members
  for delete using (public.is_family_member(family_id));

-- lab_results: đọc/ghi chỉ trong gia đình mình.
create policy "lab_results_select" on public.lab_results
  for select using (public.is_family_member(family_id));
create policy "lab_results_insert" on public.lab_results
  for insert with check (public.is_family_member(family_id));
create policy "lab_results_update" on public.lab_results
  for update using (public.is_family_member(family_id));
create policy "lab_results_delete" on public.lab_results
  for delete using (public.is_family_member(family_id));

-- lab_indicators: đọc/ghi chỉ trong gia đình mình.
create policy "lab_indicators_select" on public.lab_indicators
  for select using (public.is_family_member(family_id));
create policy "lab_indicators_insert" on public.lab_indicators
  for insert with check (public.is_family_member(family_id));
create policy "lab_indicators_update" on public.lab_indicators
  for update using (public.is_family_member(family_id));
create policy "lab_indicators_delete" on public.lab_indicators
  for delete using (public.is_family_member(family_id));

-- medications: đọc/ghi chỉ trong gia đình mình.
create policy "medications_select" on public.medications
  for select using (public.is_family_member(family_id));
create policy "medications_insert" on public.medications
  for insert with check (public.is_family_member(family_id));
create policy "medications_update" on public.medications
  for update using (public.is_family_member(family_id));
create policy "medications_delete" on public.medications
  for delete using (public.is_family_member(family_id));

-- reminders: đọc/ghi chỉ trong gia đình mình.
create policy "reminders_select" on public.reminders
  for select using (public.is_family_member(family_id));
create policy "reminders_insert" on public.reminders
  for insert with check (public.is_family_member(family_id));
create policy "reminders_update" on public.reminders
  for update using (public.is_family_member(family_id));
create policy "reminders_delete" on public.reminders
  for delete using (public.is_family_member(family_id));

-- ============================================================================
-- STORAGE: bucket "lab-results" (private)
-- Tạo bucket trong Dashboard > Storage > New bucket, tên "lab-results",
-- chọn Private (không public). File PDF/ảnh chỉ đọc được qua signed URL
-- hoặc khi user đã đăng nhập và thuộc gia đình sở hữu file.
-- Không tạo policy Storage bằng SQL ở đây vì tên bucket và policy Storage
-- nên kiểm chứng trực tiếp trong Dashboard ở Tuần 1 (xem week1-checklist.md
-- bước 3). Quy tắc cần đặt trong Dashboard > Storage > Policies:
--   - Chỉ user đã đăng nhập mới upload vào thư mục của gia đình mình.
--   - Chỉ thành viên gia đình mới tải file về.
-- ============================================================================
