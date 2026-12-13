# Rà soát bảo mật migration v2 (bản nháp, chưa chạy) — 11/12/2026

Phạm vi: đọc `supabase-migration-v2.sql` đối chiếu schema tuần 1
(`files/week1-supabase/supabase-schema.sql`). Chưa chạy SQL nào lên Supabase,
chưa sửa file migration gốc (đã commit ở `b59daa6`). Các đoạn SQL dưới đây là
bản vá đề xuất chèn vào migration **trước dòng `commit;`** nếu nguyxn duyệt.

## Lỗ hổng tìm thấy

### 1. Xóa mềm thành viên không thu hồi quyền (quan trọng nhất)
`is_family_member()` (tuần 1) và `is_family_writer()` / `is_family_owner()`
(migration v2 mục b2) không kiểm tra `deleted_at`. Sau khi migration chạy,
nếu app "xóa" một thành viên bằng cách đặt `family_members.deleted_at`,
người đó vẫn đọc/ghi được toàn bộ dữ liệu sức khỏe của gia đình qua RLS.
Tương tự, gia đình đã xóa mềm vẫn truy cập được. File migration chỉ ghi
"app phải tự lọc deleted_at khi đọc" — lọc ở app không chặn được truy vấn
trực tiếp qua API.

### 2. Member tự tạo owner mới được
Trigger `guard_family_member_role` chỉ chặn **UPDATE** cột `role`.
Policy `family_members_insert` cho writer insert dòng mới với bất kỳ
`role` nào, kể cả `role='owner'` cho một tài khoản khác. Member cũng
update được `user_id` của dòng thành viên khác và delete được dòng của
owner (policy delete chỉ xét writer).

### 3. Owner tự nâng gói premium miễn phí
`families_update` cho owner sửa mọi cột, gồm `plan`/`plan_expires_at`;
`families_insert` cũng không chặn tạo gia đình với `plan='premium'` sẵn.
Khi gắn thanh toán 49.000đ/tháng sau này, đây là đường bypass nếu không
siết từ đầu.

### Đã biết từ trước (không phải phát hiện mới)
Viewer vẫn upload/xóa file ở tầng Storage — migration đã ghi rõ và hoãn
tới khi có quy ước đường dẫn `<family_id>/...` ở tuần 2.

## SQL vá đề xuất (chèn trước `commit;`, sau mục c2)

```sql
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
```

Lưu ý khi áp dụng:
- Người tạo gia đình vẫn là owner qua `created_by` kể cả khi dòng
  `family_members` của họ bị xóa mềm — muốn thu hồi cả người tạo thì phải
  chuyển `created_by` hoặc xóa cứng, đây là quyết định sản phẩm.
- Kiểm thử tay bổ sung vào mục kiểm tra cuối migration: (i) đặt
  `deleted_at` cho 1 member test → tài khoản đó đọc phải bị RLS từ chối;
  (ii) member insert dòng `role='owner'` → bị trigger chặn;
  (iii) owner update `plan='premium'` qua app → bị trigger chặn.
- SQL trên chưa được chạy thử trên Postgres/Supabase thật; cần chạy trên
  project test hoặc rà soát lại trong SQL Editor trước khi áp dụng, đúng
  quy trình sao lưu đã ghi trong migration.
