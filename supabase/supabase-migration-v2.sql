-- ============================================================================
-- ⚠️  DRAFT — CHƯA CHẠY. Đọc kỹ, sao lưu, rồi mới chạy trong SQL Editor.
-- FamCare - Sổ Sức Khỏe Gia Đình
-- Migration v2 (bản nháp chuẩn bị Tuần 2, dựa trên 3 điểm lệch ghi trong
-- PRD v1.2 giữa PRD và schema Tuần 1):
--   (a) lab_results.status thêm 'failed' cho pipeline AI lỗi;
--   (b) family_members thêm cột role (owner/member/viewer), viewer chỉ đọc;
--   (c) thêm deleted_at (xóa mềm) cho 6 bảng + cột plan (free/premium)
--       trên families.
--
-- Cách chạy an toàn:
--   1. Sao lưu trước (Dashboard > Database > Backups; gói miễn phí thì
--      xuất thủ công các bảng và lưu local).
--   2. Đọc toàn bộ file, đặc biệt phần policy ở mục (b).
--   3. Chạy trong Supabase Dashboard > SQL Editor > New query, dán toàn bộ
--      file, bấm Run. File bọc trong transaction: lỗi giữa chừng thì
--      rollback toàn bộ, không để lại trạng thái nửa vời.
--   4. Chạy các câu kiểm tra ở cuối file (đang để dạng comment) để xác nhận.
--
-- Không chứa key hay thông tin đăng nhập thật. Không tự chạy file này từ
-- script/CI khi chưa có người rà soát.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- (a) lab_results.status: thêm 'failed'
-- Schema Tuần 1: check (status in ('pending','processing','ready','verified'))
-- Constraint inline nên tên mặc định là lab_results_status_check; nếu tên
-- thực tế khác, câu drop bên dưới không lỗi (if exists) nhưng constraint cũ
-- sẽ còn đó và 'failed' vẫn bị chặn — kiểm tra bằng câu truy vấn ở cuối file.
-- ---------------------------------------------------------------------------
alter table public.lab_results
  drop constraint if exists lab_results_status_check;

alter table public.lab_results
  add constraint lab_results_status_check
  check (status in ('pending', 'processing', 'ready', 'verified', 'failed'));

comment on column public.lab_results.status is
  'pending: vừa upload; processing: AI đang trích xuất; ready: có chỉ số nháp chờ xác nhận; verified: người dùng đã xác nhận; failed: AI lỗi, chờ thử lại hoặc nhập tay.';

-- ---------------------------------------------------------------------------
-- (b1) family_members.role: owner / member / viewer
-- Mặc định 'member' để không phá dữ liệu cũ. Người tạo gia đình (có dòng
-- family_members với user_id = families.created_by) được nâng thành 'owner'.
-- Thành viên chưa có tài khoản (user_id null, ví dụ bố/mẹ) giữ 'member';
-- role chỉ có tác dụng khi user_id đăng nhập thật, vì RLS xét auth.uid().
-- ---------------------------------------------------------------------------
alter table public.family_members
  add column if not exists role text not null default 'member'
  check (role in ('owner', 'member', 'viewer'));

comment on column public.family_members.role is
  'owner: toàn quyền trong gia đình; member: đọc/ghi; viewer: chỉ đọc. Chỉ có tác dụng khi user_id đã đăng nhập.';

update public.family_members m
set role = 'owner'
from public.families f
where m.family_id = f.id
  and m.user_id is not null
  and m.user_id = f.created_by
  and m.role <> 'owner';

create index if not exists family_members_family_role_idx
  on public.family_members (family_id, role);

-- ---------------------------------------------------------------------------
-- (b2) Hàm hỗ trợ phân quyền theo role
-- is_family_member() của Tuần 1 GIỮ NGUYÊN: dùng cho quyền ĐỌC, gồm cả
-- viewer (người tạo gia đình hoặc có dòng trong family_members).
-- Hai hàm mới dùng cho quyền GHI:
--   is_family_writer(): owner/member, hoặc người tạo gia đình;
--   is_family_owner() : owner, hoặc người tạo gia đình.
-- Lưu ý: người tạo gia đình luôn là writer/owner kể cả khi chưa có dòng
-- family_members cho chính họ, để không tự khóa mình ra ngoài.
-- ---------------------------------------------------------------------------
create or replace function public.is_family_writer(p_family_id uuid)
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
    where m.family_id = p_family_id
      and m.user_id = auth.uid()
      and m.role in ('owner', 'member')
  );
$$;

create or replace function public.is_family_owner(p_family_id uuid)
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
    where m.family_id = p_family_id
      and m.user_id = auth.uid()
      and m.role = 'owner'
  );
$$;

-- ---------------------------------------------------------------------------
-- (b3) Chặn tự nâng quyền: chỉ owner mới đổi được cột role.
-- Không có trigger này, một member có thể tự sửa role của mình thành owner
-- qua policy update của family_members. Trigger chạy trước update; nếu role
-- thay đổi mà người sửa không phải owner thì báo lỗi. Service role / SQL
-- Editor (auth.uid() null) không bị chặn để còn quản trị được bằng tay.
-- ---------------------------------------------------------------------------
create or replace function public.guard_family_member_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.role is distinct from old.role
     and auth.uid() is not null
     and not public.is_family_owner(old.family_id) then
    raise exception 'Chỉ owner mới được thay đổi vai trò thành viên';
  end if;
  return new;
end;
$$;

drop trigger if exists family_members_guard_role on public.family_members;
create trigger family_members_guard_role
  before update on public.family_members
  for each row execute function public.guard_family_member_role();

-- ---------------------------------------------------------------------------
-- (b4) Cập nhật policy GHI: viewer chỉ đọc.
-- Policy SELECT giữ nguyên (is_family_member, gồm viewer).
-- Policy INSERT/UPDATE/DELETE của các bảng dữ liệu đổi sang is_family_writer.
-- Riêng families: update chỉ owner (đổi tên/gói là việc quản trị), delete
-- giữ nguyên chỉ người tạo. family_members: thêm/sửa/xóa thành viên là việc
-- của writer, nhưng đổi role bị trigger ở (b3) chặn thêm một lớp.
-- Drop rồi tạo lại cùng tên để file chạy lại được mà không lỗi trùng policy.
-- ---------------------------------------------------------------------------

-- families
drop policy if exists "families_update" on public.families;
create policy "families_update" on public.families
  for update using (public.is_family_owner(id))
  with check (public.is_family_owner(id));
-- families_select / families_insert / families_delete: giữ nguyên Tuần 1.

-- family_members
drop policy if exists "family_members_insert" on public.family_members;
create policy "family_members_insert" on public.family_members
  for insert with check (public.is_family_writer(family_id));
drop policy if exists "family_members_update" on public.family_members;
create policy "family_members_update" on public.family_members
  for update using (public.is_family_writer(family_id))
  with check (public.is_family_writer(family_id));
drop policy if exists "family_members_delete" on public.family_members;
create policy "family_members_delete" on public.family_members
  for delete using (public.is_family_writer(family_id));
-- family_members_select: giữ nguyên (viewer đọc được).

-- lab_results
drop policy if exists "lab_results_insert" on public.lab_results;
create policy "lab_results_insert" on public.lab_results
  for insert with check (public.is_family_writer(family_id));
drop policy if exists "lab_results_update" on public.lab_results;
create policy "lab_results_update" on public.lab_results
  for update using (public.is_family_writer(family_id))
  with check (public.is_family_writer(family_id));
drop policy if exists "lab_results_delete" on public.lab_results;
create policy "lab_results_delete" on public.lab_results
  for delete using (public.is_family_writer(family_id));
-- lab_results_select: giữ nguyên.

-- lab_indicators
drop policy if exists "lab_indicators_insert" on public.lab_indicators;
create policy "lab_indicators_insert" on public.lab_indicators
  for insert with check (public.is_family_writer(family_id));
drop policy if exists "lab_indicators_update" on public.lab_indicators;
create policy "lab_indicators_update" on public.lab_indicators
  for update using (public.is_family_writer(family_id))
  with check (public.is_family_writer(family_id));
drop policy if exists "lab_indicators_delete" on public.lab_indicators;
create policy "lab_indicators_delete" on public.lab_indicators
  for delete using (public.is_family_writer(family_id));
-- lab_indicators_select: giữ nguyên.

-- medications
drop policy if exists "medications_insert" on public.medications;
create policy "medications_insert" on public.medications
  for insert with check (public.is_family_writer(family_id));
drop policy if exists "medications_update" on public.medications;
create policy "medications_update" on public.medications
  for update using (public.is_family_writer(family_id))
  with check (public.is_family_writer(family_id));
drop policy if exists "medications_delete" on public.medications;
create policy "medications_delete" on public.medications
  for delete using (public.is_family_writer(family_id));
-- medications_select: giữ nguyên.

-- reminders
drop policy if exists "reminders_insert" on public.reminders;
create policy "reminders_insert" on public.reminders
  for insert with check (public.is_family_writer(family_id));
drop policy if exists "reminders_update" on public.reminders;
create policy "reminders_update" on public.reminders
  for update using (public.is_family_writer(family_id))
  with check (public.is_family_writer(family_id));
drop policy if exists "reminders_delete" on public.reminders;
create policy "reminders_delete" on public.reminders
  for delete using (public.is_family_writer(family_id));
-- reminders_select: giữ nguyên.

-- Lưu ý Storage: 4 policy hiện tại trên bucket lab-results mới chặn ở mức
-- "đã đăng nhập", viewer vẫn upload/xóa file được ở tầng Storage. Siết theo
-- family_id (đoạn đầu của đường dẫn file) + role là việc riêng, làm sau khi
-- quy ước đường dẫn <family_id>/<member_id>/<lab_result_id> đã áp dụng ở
-- Tuần 2. Chưa sửa Storage policy trong migration này để tránh khóa nhầm
-- file cũ có đường dẫn khác quy ước.

-- ---------------------------------------------------------------------------
-- (c1) deleted_at: xóa mềm cho cả 6 bảng.
-- null = chưa xóa. App PHẢI tự lọc "deleted_at is null" trong mọi truy vấn
-- đọc; RLS không tự ẩn dòng đã xóa mềm (cố ý, để còn khôi phục/audit được
-- và để update đặt deleted_at không tự chặn chính nó).
-- Xóa cứng (delete thật) vẫn giữ cho trường hợp người dùng yêu cầu xóa dữ
-- liệu theo chính sách riêng tư.
-- ---------------------------------------------------------------------------
alter table public.families
  add column if not exists deleted_at timestamptz;
alter table public.family_members
  add column if not exists deleted_at timestamptz;
alter table public.lab_results
  add column if not exists deleted_at timestamptz;
alter table public.lab_indicators
  add column if not exists deleted_at timestamptz;
alter table public.medications
  add column if not exists deleted_at timestamptz;
alter table public.reminders
  add column if not exists deleted_at timestamptz;

comment on column public.lab_results.deleted_at is
  'Xóa mềm: null = chưa xóa. App phải lọc deleted_at is null khi đọc.';

create index if not exists families_alive_idx
  on public.families (created_by) where deleted_at is null;
create index if not exists family_members_alive_idx
  on public.family_members (family_id) where deleted_at is null;
create index if not exists lab_results_alive_idx
  on public.lab_results (family_id, member_id) where deleted_at is null;
create index if not exists lab_indicators_alive_idx
  on public.lab_indicators (member_id, indicator_name) where deleted_at is null;
create index if not exists medications_alive_idx
  on public.medications (family_id, member_id) where deleted_at is null;
create index if not exists reminders_alive_idx
  on public.reminders (family_id, remind_at) where deleted_at is null;

-- ---------------------------------------------------------------------------
-- (c2) families.plan: gói free/premium, chuẩn bị cho freemium 49.000đ/tháng.
-- Chỉ chuẩn bị cột dữ liệu; chưa có thanh toán, chưa chặn tính năng theo gói
-- ở MVP. plan_expires_at null khi đang free hoặc premium không thời hạn
-- (ví dụ gia đình beta được tặng).
-- ---------------------------------------------------------------------------
alter table public.families
  add column if not exists plan text not null default 'free'
  check (plan in ('free', 'premium'));

alter table public.families
  add column if not exists plan_expires_at timestamptz;

comment on column public.families.plan is
  'Gói của gia đình: free hoặc premium (freemium 49.000đ/tháng là mức giá test). Chưa gắn thanh toán ở MVP.';


-- ============================================================================
-- (d) Vá bảo mật phân quyền (duyệt 13/12/2026, xem migration-v2-security-review.md)
-- Chưa chạy thử trên Postgres/Supabase thật — chạy trên project test trước.
-- ============================================================================

-- (d1) Thu hồi quyền khi xóa mềm: định nghĩa lại 3 hàm sau khi
-- deleted_at đã tồn tại (mục c1). Viewer vẫn đọc được như cũ.
create or replace function public.is_family_member(p_family_id uuid)
returns boolean language sql stable security definer
set search_path = public as $$
  select exists (
    select 1 from public.families f
    where f.id = p_family_id and f.created_by = auth.uid()
      and f.deleted_at is null
  ) or exists (
    select 1 from public.family_members m
    join public.families f on f.id = m.family_id
    where m.family_id = p_family_id and m.user_id = auth.uid()
      and m.deleted_at is null and f.deleted_at is null
  );
$$;

create or replace function public.is_family_writer(p_family_id uuid)
returns boolean language sql stable security definer
set search_path = public as $$
  select exists (
    select 1 from public.families f
    where f.id = p_family_id and f.created_by = auth.uid()
      and f.deleted_at is null
  ) or exists (
    select 1 from public.family_members m
    join public.families f on f.id = m.family_id
    where m.family_id = p_family_id and m.user_id = auth.uid()
      and m.role in ('owner', 'member')
      and m.deleted_at is null and f.deleted_at is null
  );
$$;

create or replace function public.is_family_owner(p_family_id uuid)
returns boolean language sql stable security definer
set search_path = public as $$
  select exists (
    select 1 from public.families f
    where f.id = p_family_id and f.created_by = auth.uid()
      and f.deleted_at is null
  ) or exists (
    select 1 from public.family_members m
    join public.families f on f.id = m.family_id
    where m.family_id = p_family_id and m.user_id = auth.uid()
      and m.role = 'owner'
      and m.deleted_at is null and f.deleted_at is null
  );
$$;

-- (d2) Chặn tạo owner / đổi user_id / xóa owner bởi người không phải owner.
create or replace function public.guard_family_member_insert()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if auth.uid() is not null
     and new.role <> 'member'
     and not public.is_family_owner(new.family_id) then
    raise exception 'Chỉ owner mới được thêm thành viên với vai trò owner/viewer';
  end if;
  return new;
end;
$$;
drop trigger if exists family_members_guard_insert on public.family_members;
create trigger family_members_guard_insert
  before insert on public.family_members
  for each row execute function public.guard_family_member_insert();

-- Mở rộng trigger update sẵn có: chặn cả đổi user_id/family_id.
create or replace function public.guard_family_member_role()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if auth.uid() is not null
     and not public.is_family_owner(old.family_id)
     and (new.role is distinct from old.role
          or new.user_id is distinct from old.user_id
          or new.family_id is distinct from old.family_id) then
    raise exception 'Chỉ owner mới được thay đổi vai trò/tài khoản thành viên';
  end if;
  return new;
end;
$$;

create or replace function public.guard_family_member_delete()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if auth.uid() is not null
     and old.role = 'owner'
     and not public.is_family_owner(old.family_id) then
    raise exception 'Chỉ owner mới được xóa owner';
  end if;
  return old;
end;
$$;
drop trigger if exists family_members_guard_delete on public.family_members;
create trigger family_members_guard_delete
  before delete on public.family_members
  for each row execute function public.guard_family_member_delete();

-- (d3) Gói premium chỉ đổi qua service role / SQL Editor (auth.uid() null),
-- không qua app. Tạo gia đình mới luôn bắt đầu ở free.
create or replace function public.guard_family_plan()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if auth.uid() is not null then
    if tg_op = 'INSERT' and (new.plan <> 'free'
        or new.plan_expires_at is not null) then
      raise exception 'Gia đình mới phải bắt đầu ở gói free';
    end if;
    if tg_op = 'UPDATE' and (new.plan is distinct from old.plan
        or new.plan_expires_at is distinct from old.plan_expires_at) then
      raise exception 'Gói premium chỉ được cập nhật qua hệ thống thanh toán';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists families_guard_plan on public.families;
create trigger families_guard_plan
  before insert or update on public.families
  for each row execute function public.guard_family_plan();

commit;

-- ============================================================================
-- Kiểm tra sau khi chạy (bỏ comment từng câu, chạy trong SQL Editor):
--
-- 1) Trạng thái failed đã được nhận:
--    select pg_get_constraintdef(oid) from pg_constraint
--    where conname = 'lab_results_status_check';
--
-- 2) Cột role / plan / deleted_at đã có:
--    select table_name, column_name from information_schema.columns
--    where table_schema = 'public'
--      and column_name in ('role', 'plan', 'plan_expires_at', 'deleted_at')
--    order by table_name, column_name;
--
-- 3) RLS vẫn bật cả 6 bảng:
--    select tablename, rowsecurity from pg_tables
--    where schemaname = 'public' order by tablename;
--
-- 4) Kiểm thử tay bằng 2 tài khoản test: đặt 1 thành viên role='viewer',
--    đăng nhập tài khoản đó, xác nhận đọc được nhưng insert/update/delete
--    đều bị RLS từ chối; tài khoản owner/member vẫn ghi được bình thường.
-- ============================================================================
