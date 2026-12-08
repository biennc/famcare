# FamCare — Flutter Starter (Tuần 1, Supabase)

Starter tối thiểu cho MVP FamCare. Chỉ làm 3 việc: đăng nhập email,
đọc danh sách gia đình, tạo 1 gia đình mẫu để test insert/select + RLS.
Upload PDF và AI trích xuất chỉ số làm ở tuần 2.

## 1. Chuẩn bị

- Cài Flutter theo hướng dẫn chính thức, rồi kiểm tra:
  ```powershell
  flutter doctor
  ```
- Tạo project Flutter (chạy trong thư mục bạn muốn đặt code, ví dụ
  `D:\WorkSpace\me\famcare`):
  ```powershell
  flutter create --org com.famcare --project-name famcare .
  ```
- Copy toàn bộ nội dung thư mục này (`pubspec.yaml`, `lib/`) đè lên
  project vừa tạo. Giữ lại các thư mục `android/`, `ios/`, `web/`
  mà `flutter create` vừa sinh ra.

## 2. Cấu hình Supabase (không commit key)

Tạo file `.env` ở thư mục gốc của project Flutter (cùng cấp với
`pubspec.yaml`):

```env
SUPABASE_URL=https://xxxx.supabase.co
SUPABASE_ANON_KEY=eyJ...
```

Lấy 2 giá trị này trong Supabase Dashboard > Project Settings > API.
Xem thêm bước 2 và bước 8 trong `week1-checklist.md`.

Thêm dòng sau vào `.gitignore` của project Flutter nếu chưa có:

```
.env
```

Kiểm tra bằng lệnh (phải in ra `.env` thì mới đúng):

```powershell
git check-ignore .env
```

## 3. Chạy app

```powershell
flutter pub get
flutter run
```

Chọn thiết bị chạy: máy ảo Android, điện thoại thật, hoặc Chrome
(`flutter run -d chrome`).

## 4. Test nhanh (theo week1-checklist.md bước 10–11)

1. Đăng ký 1 tài khoản test bằng email của chính bạn, mật khẩu từ 8 ký tự.
2. Đăng nhập, màn hình Home hiện email của bạn.
3. Bấm **Tạo gia đình mẫu**, nhập tên gia đình, bấm lưu.
4. Mở Supabase Dashboard > Table Editor > bảng `families`: phải thấy
   đúng 1 dòng vừa tạo. Bảng `family_members` phải có 1 dòng là bạn.
5. Đăng xuất, đăng ký tài khoản test thứ hai: tài khoản này **không**
   được thấy gia đình của tài khoản đầu tiên — đó là RLS hoạt động đúng.
6. Xóa dữ liệu test trước khi sang tuần 2.

## Cấu trúc file

| File | Vai trò |
| --- | --- |
| `pubspec.yaml` | Khai báo package `supabase_flutter`, `flutter_dotenv` |
| `lib/main.dart` | Khởi tạo Supabase từ `.env` rồi chạy app |
| `lib/config/supabase_config.dart` | Đọc `SUPABASE_URL` và `SUPABASE_ANON_KEY` từ `.env` |
| `lib/screens/home_screen.dart` | Màn hình Home: đăng nhập email, danh sách gia đình, tạo gia đình mẫu |

## Lưu ý

- Nút **Tải lên kết quả xét nghiệm** trong Home chỉ là placeholder,
  bấm vào sẽ báo "Tuần 2" — luồng upload PDF + Gemini làm ở tuần 2.
- Nút **Tạo gia đình mẫu** chỉ phục vụ test tuần 1, sẽ bỏ ở tuần sau.
- Project Supabase Free bị pause sau 1 tuần không hoạt động — mở app
  hoặc Dashboard ít nhất 1 lần mỗi tuần trong lúc làm MVP.
