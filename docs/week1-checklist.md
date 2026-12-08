# FamCare — Tuần 1 với Supabase (3–4 buổi tối)

Mục tiêu cuối tuần 1: có project Supabase chạy được, có đủ 6 bảng + RLS,
có bucket `lab-results` riêng tư, app Flutter kết nối được Supabase,
đăng nhập email thành công và insert/select 1 dòng thử.

> Không có key hay mật khẩu thật trong tài liệu này. Lấy URL và anon key
> từ Supabase Dashboard của chính bạn ở bước 2, và chỉ lưu vào file `.env`
> local (file này đã nằm trong `.gitignore` của starter).

## Buổi 1 — Tạo project Supabase (khoảng 30–45 phút)

### Bước 1. Tạo project miễn phí
1. Mở https://supabase.com/dashboard và đăng nhập bằng tài khoản GitHub.
2. Bấm **New project**, đặt tên `famcare`, chọn Organization của bạn.
3. Đặt **Database Password** mạnh và lưu vào trình quản lý mật khẩu — sẽ cần
   khi kết nối trực tiếp tới Postgres.
4. Chọn Region gần nhất, ví dụ **Singapore (Southeast Asia)**.
5. Bấm **Create new project** và chờ 1–2 phút cho project khởi tạo xong.

**Thành công khi:** Dashboard hiện project `famcare` với trạng thái Active,
không báo lỗi.

### Bước 2. Lấy URL và anon key
1. Trong Dashboard, vào **Project Settings** (biểu tượng bánh răng) >
   **API**.
2. Copy **Project URL** và **anon public key** vào một file tạm local.
   Không đăng 2 giá trị này lên GitHub, Zalo hay nhóm chat.

**Thành công khi:** bạn có 2 giá trị dạng `https://xxxx.supabase.co`
và một chuỗi JWT dài bắt đầu bằng `eyJ...`.

## Buổi 2 — Chạy schema SQL + tạo bucket (khoảng 45–60 phút)

### Bước 3. Chạy file schema
1. Trong Dashboard, vào **SQL Editor** > **New query**.
2. Mở file `supabase-schema.sql` trong thư mục này, copy toàn bộ nội dung,
   dán vào khung query, bấm **Run**.
3. Nếu báo lỗi, đọc dòng lỗi đầu tiên, sửa đúng chỗ đó rồi chạy lại toàn
   bộ file — file dùng `create table if not exists` nên chạy lại an toàn.

**Thành công khi:** kết quả báo `Success. No rows returned` (hoặc tương tự),
và trong **Table Editor** hiện đủ 6 bảng: `families`, `family_members`,
`lab_results`, `lab_indicators`, `medications`, `reminders`.

### Bước 4. Kiểm tra RLS đã bật
1. Trong **Table Editor**, mở từng bảng và kiểm tra cột RLS hiện trạng thái
   **enabled** (hoặc chạy lại câu lệnh trong SQL Editor):
   ```sql
   select tablename, rowsecurity from pg_tables
   where schemaname = 'public'
   order by tablename;
   ```
2. Kỳ vọng: cả 6 bảng đều có `rowsecurity = true`.

**Thành công khi:** cả 6 bảng đều bật RLS. Đây là ranh giới bảo mật thật
của FamCare: không bật RLS thì user có thể đọc chéo dữ liệu gia đình khác.

### Bước 5. Tạo Storage bucket `lab-results` (private)
1. Vào **Storage** > **New bucket**, tên `lab-results`.
2. **Không** tick Public — để mặc định **Private**.
3. Bấm **Create bucket**.
4. Vào **Storage > Policies** của bucket này và đặt 2 policy:
   - Chỉ user đã đăng nhập mới được upload file vào bucket.
   - Chỉ user đã đăng nhập mới được tải file về (sau này siết thêm theo
     `family_id` khi có luồng upload thật ở tuần 2–3).

**Thành công khi:** bucket `lab-results` hiện trong danh sách Storage với
trạng thái Private.

## Buổi 3 — Tạo app Flutter và nối Supabase (khoảng 60–90 phút)

### Bước 6. Kiểm tra Flutter trên laptop Windows
Mở **PowerShell** (không phải cmd) và chạy:

```powershell
flutter doctor
```

**Thành công khi:** `flutter doctor` báo Flutter, Dart, Android toolchain
đã sẵn sàng (dấu tick xanh). Nếu thiếu Android SDK hoặc Visual Studio,
cài theo đúng hướng dẫn mà `flutter doctor` in ra, rồi chạy lại.

### Bước 7. Tạo project Flutter từ starter trong thư mục này
```powershell
cd D:\WorkSpace\me\famcare
flutter create --org com.famcare --project-name famcare .
```

Sau đó copy nội dung thư mục `flutter-starter/` trong gói tuần 1 này
đè lên project vừa tạo (giữ lại thư mục `android/`, `ios/`, `web/`
mà `flutter create` vừa sinh ra).

**Thành công khi:** thư mục project có `pubspec.yaml`, `lib/main.dart`,
`lib/config/supabase_config.dart`, `lib/screens/home_screen.dart`.

### Bước 8. Cài package và tạo file `.env`
```powershell
flutter pub get
```

Tạo file `.env` ở thư mục gốc của project Flutter (cùng cấp với
`pubspec.yaml`), điền URL và anon key lấy ở bước 2:

```env
SUPABASE_URL=https://xxxx.supabase.co
SUPABASE_ANON_KEY=eyJ...
```

Không commit file `.env` lên Git. Kiểm tra bằng lệnh:

```powershell
git check-ignore .env
```

**Thành công khi:** lệnh trên in ra `.env` (nghĩa là file đã bị ignore).

### Bước 9. Bật đăng nhập email trong Supabase Auth
1. Trong Dashboard, vào **Authentication > Providers**.
2. Bật **Email** provider (mặc định thường đã bật).
3. Ở phần **Confirm email**, để mặc định bật cho beta thật; khi test
   local ở bước 10, nếu muốn đăng nhập ngay không cần mở email xác nhận,
   có thể tạm tắt **Confirm email** rồi bật lại trước khi mời beta.

**Thành công khi:** provider Email hiện trạng thái Enabled.

## Buổi 4 — Test Auth + insert/select (khoảng 45–60 phút)

### Bước 10. Chạy app và đăng ký tài khoản test
```powershell
flutter run
```

1. Nhập email test của chính bạn (ví dụ email cá nhân) và mật khẩu từ
   8 ký tự trở lên, bấm đăng ký trong app.
2. Nếu bật xác nhận email, mở hộp thư và bấm link xác nhận, rồi đăng
   nhập lại trong app.

**Thành công khi:** màn hình Home của FamCare hiện ra, hiển thị email
của bạn và dòng "Đã đăng nhập".

### Bước 11. Test insert/select 1 gia đình
1. Trong app, bấm **Tạo gia đình mẫu** trên màn hình Home (nút này chỉ
   có trong starter tuần 1, sẽ bỏ ở tuần sau).
2. Nhập tên gia đình, bấm lưu.
3. Mở Supabase Dashboard > **Table Editor** > bảng `families`: phải
   thấy đúng 1 dòng vừa tạo, với `created_by` là id tài khoản test.
4. Mở bảng `family_members`: phải thấy 1 dòng thành viên là chính bạn.

**Thành công khi:** dữ liệu tạo trong app xuất hiện trong Dashboard, và
khi đăng xuất rồi đăng nhập bằng tài khoản khác (tạo thêm 1 tài khoản
test thứ hai), tài khoản thứ hai **không** thấy gia đình của tài khoản
đầu tiên — đó là RLS đang hoạt động đúng.

### Bước 12. Dọn dẹp dữ liệu test
Xóa 2 tài khoản test và các dòng test trong Dashboard >
**Authentication > Users** và **Table Editor**, để tuần 2 bắt đầu
với database sạch.

**Thành công khi:** các bảng `families` và `family_members` trống trở lại.

## Lưu ý keep-alive: project miễn phí bị pause sau 1 tuần ít hoạt động

Supabase Free sẽ tạm dừng (pause) project sau **1 tuần không có hoạt động**.
Project bị pause thì app không kết nối được cho tới khi bạn vào Dashboard
bấm **Restore / Unpause**.

Cách tránh bị pause trong lúc làm MVP ngoài giờ:
- Mở app hoặc gọi API ít nhất 1–2 lần mỗi tuần (chỉ cần đăng nhập và
  mở màn hình Home là đủ tính là hoạt động).
- Đặt nhắc lịch cố định mỗi Chủ nhật tối: mở Dashboard Supabase 1 lần.
- Khi nào lên Pro ($25/tháng) thì project không bao giờ bị pause nữa —
  chỉ cân nhắc khi đã có người dùng beta thật, chưa cần ở tuần 1.

## Checklist tổng kết tuần 1

- [ ] Project Supabase `famcare` đã tạo, Region Singapore
- [ ] Đã lấy Project URL + anon key, chỉ lưu local trong `.env`
- [ ] Đã chạy `supabase-schema.sql` thành công, đủ 6 bảng
- [ ] RLS bật trên cả 6 bảng
- [ ] Bucket `lab-results` đã tạo, ở chế độ Private
- [ ] `flutter doctor` không còn lỗi chặn
- [ ] App Flutter chạy được, đăng nhập email thành công
- [ ] Insert/select 1 gia đình test thành công, RLS chặn đọc chéo
- [ ] Đã xóa dữ liệu test, database sạch cho tuần 2

Tuần 2 sẽ làm: upload PDF thật lên bucket `lab-results`, gọi Gemini
trích xuất chỉ số theo JSON schema, và màn hình xác nhận trước khi lưu.
