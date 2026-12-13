# FamCare — Kế hoạch xây dựng app chi tiết và chia việc cho AI agent

> **Mục đích:** tài liệu này để nguyxn copy từng ticket giao cho một AI agent
> khác (Agent B), trong khi Mu Sẻ (Agent A) giữ vai trò lập kế hoạch, rà soát
> và nghiệm thu. Mỗi ticket ghi rõ ai làm, đầu vào ở đâu, đầu ra ở đâu, tiêu
> chí nghiệm thu kiểm thử được, và cách kiểm chứng — agent nhận việc không
> cần đoán.
>
> **Sản phẩm:** FamCare - Sổ Sức Khỏe Gia Đình. Con 25–35 tuổi quản lý hồ sơ
> sức khỏe cho bố/mẹ bệnh mãn tính: lưu kết quả xét nghiệm, AI giải thích chỉ
> số bằng tiếng Việt dễ hiểu, biểu đồ xu hướng, nhắc thuốc/tái khám, chia sẻ
> trong gia đình.
>
> **Stack đã chốt (PRD v1.2, 11/12/2026):** Flutter + Supabase (Postgres,
> Auth, Storage, Edge Functions Deno/TypeScript) + Gemini. Chỉ 7 tính năng P0;
> chẩn đoán, chat bác sĩ, đặt lịch khám bị loại có chủ đích. KPI MVP: 10 gia
> đình beta, AI trích xuất chính xác >90%, retention tuần 2 đạt 30%. Giá test
> đầu tiên: freemium 49.000đ/tháng/gia đình.
>
> **Repo:** `biennc/famcare` (public). Commit đã có: `3f1c8da` (tuần 1 schema
> + Flutter starter), `ed1436c` (sửa thứ tự hàm `is_family_member()`),
> `b59daa6` (chuẩn bị tuần 2). Đường dẫn workspace trong tài liệu này là
> đường dẫn trên máy của Mu Sẻ; khi giao cho Agent B ở máy khác, nguyxn cần
> đính kèm file hoặc chỉ vào file tương ứng trong repo.

---

## 1. Ảnh chụp trạng thái hiện tại

### 1.1 Đã xong (có bằng chứng)

| Việc | Bằng chứng |
|---|---|
| PRD v1.2 Supabase, 22 trang | `files/prd-mvp-ho-so-suc-khoe-gia-dinh/prd-mvp-ho-so-suc-khoe-gia-dinh.pdf`, outline tại `files/prd-mvp-ho-so-suc-khoe-gia-dinh/.src/OUTLINE.md` |
| Repo `biennc/famcare` public + first commit | `3f1c8da`, sửa schema `ed1436c`, chuẩn bị tuần 2 `b59daa6` |
| Supabase project `famcare`, region Singapore (Buổi 1, 08/12/2026) | nguyxn đã tạo và báo lại |
| Schema 6 bảng + RLS bật cả 6 (Buổi 2, 08/12/2026) | `files/week1-supabase/supabase-schema.sql`: `families`, `family_members`, `lab_results`, `lab_indicators`, `medications`, `reminders`; hàm `is_family_member()` |
| Bucket `lab-results` Private + 4 Storage policy chỉ `authenticated` (insert/select/update/delete) | nguyxn đã tạo và thấy đủ 4 policy |
| Flutter starter (chưa chạy thử) | `files/week1-supabase/flutter-starter/`: `pubspec.yaml`, `lib/main.dart`, `lib/config/supabase_config.dart`, `lib/screens/home_screen.dart` |
| Checklist tuần 1, tuần 2 | `files/week1-supabase/week1-checklist.md`, `files/week2-prep/week2-checklist.md` |
| Prompt + JSON schema Gemini | `files/week2-prep/gemini-extraction-prompt.md` |
| Kịch bản phỏng vấn 10 gia đình + Google Form sàng lọc | `files/famcare-interview-script-10-families/`, form: https://docs.google.com/forms/d/e/1FAIpQLSfstIgweuBV_byUAkhOZwd3p6AYXzDEO7c_1PX3NpQLXqqguQ/viewform |
| Tin nhắn tuyển phỏng vấn (bản nháp) | `files/recruitment/recruitment-messages.md` |

### 1.2 Bản nháp — đã soạn, CHƯA áp dụng

- **Migration v2** (`files/week2-prep/supabase-migration-v2.sql`): thêm
  `lab_results.status = 'failed'`, cột `family_members.role`
  (owner/member/viewer, viewer chỉ đọc), `deleted_at` cho 6 bảng,
  `families.plan` (free/premium). **Chưa chạy lên Supabase.**
- **Bản vá bảo mật migration v2**
  (`files/week2-prep/migration-v2-security-review.md`): SQL đề xuất + 3 ca
  kiểm thử tay. **Chưa gộp vào migration, chưa chạy thử trên
  Postgres/Supabase thật.** Ba lỗ hổng đã biết:
  1. *(Quan trọng nhất)* Xóa mềm bằng `deleted_at` không thu hồi quyền —
     hàm kiểm tra quyền không xét `deleted_at`, thành viên/gia đình đã
     "xóa" vẫn đọc/ghi được dữ liệu sức khỏe qua API trực tiếp.
  2. Member tự tạo dòng `role='owner'` được, đổi `user_id` của người khác
     và xóa dòng của owner được (trigger hiện chỉ chặn UPDATE cột `role`).
  3. Owner tự nâng `plan='premium'` miễn phí được (policy không chặn cột
     `plan`) — đường vòng khi gắn thanh toán sau này.
  - Đã biết từ trước: viewer vẫn upload/xóa file ở tầng Storage; hoãn tới
    khi áp quy ước đường dẫn `<family_id>/<member_id>/<lab_result_id>`.
- **Tin nhắn tuyển 10 gia đình:** đã soạn, **chưa gửi cho ai**.
- **GitLab Ultimate trial:** còn khoảng 25 ngày tính từ 08/12/2026, hết
  khoảng đầu 01/2027; nguyxn đã chọn chưa dùng vội, xong tuần 1 rồi tính.

### 1.3 Chưa làm

- **Buổi 3–4 tuần 1:** chạy Flutter trên laptop Windows, nối Supabase bằng
  `.env` local, bật Auth Email, đăng nhập test, test insert/select 1 gia
  đình + RLS chặn đọc chéo, dọn dữ liệu test. **nguyxn chủ động hoãn** —
  đây là điều kiện tiên quyết trước khi test upload trong app (tuần 2).
- Edge Function `parse-lab`, màn hình upload, màn hình xác nhận.
- Biểu đồ xu hướng, thuốc/nhắc nhở, chia sẻ gia đình Owner/Viewer trong app,
  consent/disclaimer, beta 10 gia đình.

### 1.4 Đang chặn / chờ quyết định của nguyxn

| # | Việc chờ | Ảnh hưởng |
|---|---|---|
| B1 | Chọn cách xử lý 3 lỗ hổng migration v2: (1) duyệt bản vá, gộp + commit; (2) chỉ vá lỗ hổng 1 trước; (3) giữ nguyên, ghi vào checklist xử lý sau | Chặn FAM-02, FAM-03; chạy migration chưa vá sẽ mang lỗ hổng vào dữ liệu thật |
| B2 | Xác nhận giả định quà cảm ơn 100.000đ/buổi 60 phút + beta 2 tuần, 2 buổi góp ý 15 phút | Chặn gửi tin tuyển (FAM-16) — không hứa rồi đổi sau |
| B3 | Thời điểm làm Buổi 3–4 Flutter/Auth trên laptop Windows | Chặn test upload/xác nhận trong app (FAM-06, FAM-07, FAM-08) |
| B4 | Tạo Gemini API key (tài khoản cá nhân của nguyxn) | Chặn deploy/test `parse-lab` thật (FAM-05) |

### 1.5 Giả định đang dùng (chưa xác nhận — không được hứa với người ngoài)

- Quà cảm ơn phỏng vấn 100.000đ/60 phút; beta 2 tuần + 2 buổi góp ý 15 phút.
- Giá premium 49.000đ/tháng chỉ là mức giá test trong PRD, chưa gắn thanh
  toán trong MVP.
- Thông báo đẩy qua Supabase chưa chốt; MVP dùng thông báo cục bộ trên thiết bị.
- Ước lượng "buổi tối" trong các ticket là ước lượng cho làm ngoài giờ,
  không phải cam kết lịch.

---

## 2. Luật mọi agent phải tuân thủ

Áp dụng cho cả Agent A, Agent B và bất kỳ agent nào nhận ticket FamCare.
Ticket nào mâu thuẫn với mục này thì mục này thắng; agent phải dừng và hỏi
nguyxn thay vì tự quyết.

1. **Trả lời nguyxn bằng tiếng Việt.** Commit message, PR title/description,
   comment trên GitHub viết bằng **tiếng Anh**.
2. **Không tự deploy, không push thẳng lên `main`, không merge** khi chưa
   được nguyxn duyệt **đúng hành động đó**. "Làm tiếp đi" không phải là duyệt
   deploy/merge.
3. **Trước khi push phải cho nguyxn xem diff** (file nào đổi, đổi gì) và chờ
   duyệt, trừ khi nguyxn đã duyệt rõ ticket + nhánh đó trong cùng cuộc trò
   chuyện.
4. **Không bao giờ commit secret:** `.env`, Supabase URL/anon key thật,
   service role key, Gemini API key, database password. Khóa Gemini chỉ nằm
   trong **Edge Function secrets**; `.env` của Flutter chỉ chứa
   `SUPABASE_URL` + `SUPABASE_ANON_KEY` ở máy local và phải nằm trong
   `.gitignore` (kiểm tra: `git check-ignore .env` phải in ra `.env`).
   Thấy secret trong diff thì dừng, gỡ ra, báo nguyxn — không push rồi mới xóa.
5. **Code mới từ đầu, không dùng code/dữ liệu HeySheep hay Pathomics** dưới
   mọi hình thức (kể cả "tham khảo rồi viết lại giống hệt").
6. **Kiểm chứng trước khi nói "xong":** chạy lệnh kiểm tra ghi trong ticket,
   dán output thật. Chưa chạy được thì nói rõ "chưa kiểm chứng" và lý do.
   Không bịa kết quả test, không bịa key/URL/số liệu.
7. **AI trích xuất chỉ trả JSON, người dùng xác nhận rồi mới lưu chính thức**
   (`lab_results.status`: `pending → processing → ready → verified`, lỗi thì
   `failed`). **AI không chẩn đoán**, không kê đơn, không khuyên đổi thuốc;
   `explanation_vi` chỉ giải thích khái niệm, kèm disclaimer.
8. **Không dùng dữ liệu sức khỏe thật của người khác để test.** Chỉ dùng
   phiếu của chính nguyxn đã ẩn danh hoặc phiếu mẫu tự tạo, cho tới khi có
   consent của gia đình beta. Không đưa tên/SĐT/mã bệnh nhân vào JSON, log
   hay commit.
9. **RLS là ranh giới bảo mật thật**, không phải ẩn nút trên giao diện. Mọi
   thay đổi schema/policy phải kèm ca kiểm thử: chủ gia đình đọc/ghi được,
   viewer đọc được nhưng ghi bị từ chối, người ngoài gia đình bị từ chối,
   chưa đăng nhập bị từ chối.
10. **Phạm vi cứng 7 tính năng P0.** Thấy việc ngoài phạm vi (chẩn đoán, chat
    bác sĩ, đặt lịch, thanh toán thật) thì ghi vào backlog, không tự làm.
11. **Mỗi ticket một nhánh, một PR** (xem mục 5). Không gộp việc của ticket
    khác vào cùng PR "tiện tay".

---

## 3. Vai trò: ai làm được gì

### 3.1 Agent A — Mu Sẻ (điều phối + rà soát)

- Lập kế hoạch, chia ticket, cập nhật PRD/checklist/tài liệu.
- Rà soát schema/migration/RLS, viết bản vá SQL dạng nháp, soạn câu kiểm tra.
- Soạn prompt Gemini, kịch bản phỏng vấn, tin tuyển, form sàng lọc.
- **Code review** output của Agent B: đọc diff, đối chiếu acceptance
  criteria, kiểm tra secret lọt, kiểm tra luật mục 2.
- Kiểm chứng được trong workspace: parse SQL (ví dụ bằng `pglast`), kiểm tra
  JSON schema, grep secret, đọc file, đối chiếu tài liệu.
- Push commit tài liệu/SQL nháp lên repo **sau khi nguyxn duyệt diff**.

### 3.2 Agent B — AI agent khác (thực thi ticket được giao)

- Viết code theo đúng 1 ticket: Flutter (Dart), Edge Function
  (Deno/TypeScript), SQL migration, test.
- Tự chạy kiểm tra trong môi trường của nó (analyze/test/build nếu có
  Flutter/Dart ở đó) và trả output thật.
- Trả lại: diff, danh sách file đổi, output kiểm tra, phần chưa kiểm chứng
  (theo mẫu mục 5.3). Không tự merge/deploy.

### 3.3 nguyxn — việc chỉ người thật làm được

- Thao tác Supabase Dashboard: tạo project, chạy SQL trong SQL Editor, tạo
  bucket/policy, đặt Edge Function secrets, sao lưu trước migration.
- Tạo Gemini API key bằng tài khoản cá nhân; lưu vào trình quản lý mật khẩu.
- Chạy Flutter trên laptop Windows (`flutter doctor`, `flutter run`), chụp
  màn hình lỗi/kết quả gửi lại.
- Xác nhận giả định (quà 100.000đ, beta 2 tuần), gửi tin tuyển, phỏng vấn
  10 gia đình, chốt lịch hẹn.
- Duyệt diff, duyệt merge PR, duyệt deploy — từng hành động cụ thể.
- Quyết định sản phẩm: phạm vi, giá, pivot/dừng sau beta.

### 3.4 Một agent đơn lẻ LÀM ĐƯỢC / KHÔNG làm được trong workspace này

**Làm được một mình (không cần nguyxn ngồi cạnh):**

- Đọc/sửa tài liệu, PRD, checklist, prompt, tin nhắn nháp.
- Viết code Flutter/Edge Function/SQL vào file, parse/kiểm tra cú pháp SQL
  và JSON, grep secret, soạn test plan và ca kiểm thử tay.
- Chuẩn bị commit trên nhánh riêng và trình diff cho nguyxn duyệt.

**Không làm được — phải nói rõ thay vì giả vờ đã làm:**

- **Không chạy được Flutter ở đây:** máy workspace của Mu Sẻ không có
  Flutter/Dart, nên không `flutter run`/`flutter analyze` tại đây được.
  Mọi khẳng định "app chạy được" phải dựa trên output từ laptop của nguyxn
  hoặc môi trường của Agent B.
- **Không truy cập trực tiếp file/IDE trên Windows của nguyxn.** Chỉ sửa file
  trong workspace/repo để nguyxn tải về hoặc clone.
- **Không tự tạo repo GitHub qua Muse GitHub App** — đã thử và bị
  `403 Resource not accessible by integration`; repo phải do nguyxn tạo tay
  (repo `biennc/famcare` đã tạo xong theo cách này).
- **Không tự chạy migration lên Supabase** của nguyxn, không tự đặt secret,
  không tự deploy Edge Function. Agent chỉ soạn SQL/code + hướng dẫn;
  nguyxn là người bấm Run/deploy sau khi duyệt.
- **Không tự gửi tin nhắn cho gia đình nào**, không tự phỏng vấn, không hứa
  quà/beta thay nguyxn.


---

## 4. Ticket chi tiết theo lộ trình 6 tuần

Quy ước đọc ticket: **Owner** là người chịu trách nhiệm chính; người còn lại
hỗ trợ/rà soát. "Buổi tối" ≈ 45–90 phút làm ngoài giờ. Đường dẫn
`files/...` là tắt của
`~/workspace/goals/family-health-record-mvp/files/...` trên máy Mu Sẻ; trong
repo `biennc/famcare`, các file tương ứng nằm ở `docs/`, `supabase/`,
`flutter-starter/` theo commit `b59daa6`.

### Tuần 1 (phần còn lại) — Flutter + Auth

#### FAM-01 — Hoàn thành Buổi 3–4 tuần 1: Flutter chạy, Auth, insert/select

- **Owner:** nguyxn (Agent A hướng dẫn từng bước, Agent B hỗ trợ sửa lỗi code nếu phát sinh)
- **Mục tiêu:** app Flutter chạy trên laptop Windows, đăng nhập email được, tạo được 1 gia đình mẫu, RLS chặn đọc chéo.
- **Đầu vào:** `files/week1-supabase/week1-checklist.md` (bước 6–12), `files/week1-supabase/flutter-starter/`, repo `biennc/famcare`, Project URL + anon key nguyxn đã lấy ở Buổi 1 (chỉ lưu local).
- **Đầu ra:** ảnh chụp màn hình Home đã đăng nhập; dòng `families` + `family_members` trong Dashboard; ghi chú kết quả test; dữ liệu test đã dọn. Không có file code mới bắt buộc; nếu sửa starter thì qua nhánh `fix/flutter-starter-...`.
- **Các bước:**
  1. PowerShell: `flutter doctor`, xử lý lỗi chặn theo hướng dẫn nó in ra.
  2. Clone repo, `flutter create --org com.famcare --project-name famcare .`, copy `flutter-starter/` đè lên (giữ `android/`, `ios/`, `web/`).
  3. `flutter pub get`; tạo `.env` local với `SUPABASE_URL`, `SUPABASE_ANON_KEY`; kiểm tra `git check-ignore .env`.
  4. Dashboard > Authentication > Providers: bật Email.
  5. `flutter run`; đăng ký tài khoản test; bấm "Tạo gia đình mẫu".
  6. Kiểm tra Dashboard; tạo tài khoản test thứ hai, xác nhận không thấy gia đình của tài khoản đầu.
  7. Xóa 2 tài khoản test + dữ liệu test.
- **Tiêu chí nghiệm thu:** Home hiện email + "Đã đăng nhập"; `families` có đúng 1 dòng với `created_by` là tài khoản test; `family_members` có 1 dòng là chính nguyxn; tài khoản thứ hai không thấy gia đình đó; sau dọn dẹp 2 bảng trống trở lại.
- **Kiểm chứng:** output `flutter doctor` + `flutter run` (chụp màn hình), ảnh Table Editor, ảnh tài khoản thứ hai không thấy dữ liệu. Agent không tự khẳng định thay các bằng chứng này.
- **Phụ thuộc:** không (Buổi 1–2 đã xong). **Chặn:** FAM-06, FAM-07, FAM-08.
- **Ước lượng:** 2 buổi tối (Buổi 3: 60–90 phút; Buổi 4: 45–60 phút).

#### FAM-02 — Quyết định + gộp bản vá bảo mật vào migration v2

- **Owner:** Agent A (nguyxn chọn phương án B1 trước)
- **Mục tiêu:** migration v2 hết 3 lỗ hổng đã biết, hoặc có quyết định ghi rõ là hoãn lỗ hổng nào tới khi nào.
- **Đầu vào:** `files/week2-prep/supabase-migration-v2.sql`, `files/week2-prep/migration-v2-security-review.md`.
- **Đầu ra:** bản `supabase-migration-v2.sql` đã gộp SQL vá (mục d1–d3 trong bản rà soát) chèn trước `commit;`, kèm 3 ca kiểm thử tay ở cuối file; hoặc ghi chú quyết định hoãn trong `week2-checklist.md`. Commit trên nhánh `fix/migration-v2-rls` sau khi nguyxn duyệt diff.
- **Các bước:** nguyxn chọn 1 trong 3 phương án ở B1 → Agent A gộp đúng phần đã chọn → parse SQL kiểm tra cú pháp → trình diff → nguyxn duyệt mới commit. **Không chạy SQL lên Supabase trong ticket này.**
- **Tiêu chí nghiệm thu:** (1) hàm quyền xét `deleted_at is null` cho cả thành viên và gia đình; (2) chỉ owner mới thêm `role='owner'/'viewer'`, đổi `user_id`/`family_id`, xóa owner; (3) app không tự đổi được `plan`/`plan_expires_at`, gia đình mới luôn `free`. Nếu hoãn phần nào, file phải ghi rõ phần hoãn + thời điểm xử lý.
- **Kiểm chứng:** parse SQL bằng `pglast` (ghi số câu lệnh); grep xác nhận 3 trigger/hàm vá có mặt; **ghi rõ chưa chạy thử trên Postgres/Supabase thật**.
- **Phụ thuộc:** quyết định B1 của nguyxn. **Chặn:** FAM-03.
- **Ước lượng:** 1 buổi tối.

#### FAM-03 — Sao lưu + chạy migration v2 lên Supabase + kiểm tra sau chạy

- **Owner:** nguyxn (Agent A soạn câu kiểm tra, đọc kết quả cùng nguyxn)
- **Mục tiêu:** database thật có `failed`, `role`, `deleted_at`, `plan`, và 3 lỗ hổng đã vá hoạt động đúng.
- **Đầu vào:** migration v2 đã duyệt ở FAM-02; quyền truy cập Supabase Dashboard của nguyxn.
- **Đầu ra:** ảnh chụp kết quả các câu kiểm tra cuối migration; ghi chú ngày chạy + kết quả 3 ca kiểm thử tay vào `week2-checklist.md` (Agent A cập nhật sau khi nguyxn báo).
- **Các bước:**
  1. Sao lưu: Dashboard > Database > Backups; gói miễn phí thì export thủ công các bảng, lưu local.
  2. SQL Editor > New query: dán toàn bộ migration, Run (file bọc transaction, lỗi thì rollback).
  3. Chạy câu kiểm tra cuối file: `failed` nhận được, `role` có mặt + người tạo là `owner`, 6 bảng có `deleted_at`, `families.plan='free'`, RLS vẫn bật 6 bảng.
  4. Kiểm thử tay 3 ca: đặt `deleted_at` cho member test → tài khoản đó bị RLS từ chối; member insert `role='owner'` → bị trigger chặn; owner update `plan='premium'` qua app/API → bị trigger chặn. Dọn dữ liệu test sau đó.
- **Tiêu chí nghiệm thu:** cả 4 nhóm kiểm tra trên đều đạt; không bảng nào mất RLS; dữ liệu cũ (nếu có) còn nguyên.
- **Kiểm chứng:** ảnh chụp SQL Editor + Table Editor do nguyxn gửi; Agent A đối chiếu từng dòng, không tự suy diễn.
- **Phụ thuộc:** FAM-02. **Chặn:** FAM-04 (trạng thái `failed`), FAM-13 (Owner/Viewer).
- **Ước lượng:** 1 buổi tối.

### Tuần 2 — Upload PDF + Gemini trích xuất + xác nhận

#### FAM-04 — Viết Edge Function `parse-lab` (code, chưa deploy)

- **Owner:** Agent B (Agent A review)
- **Mục tiêu:** code Deno/TypeScript hoàn chỉnh cho luồng `pending → processing → ready/failed`, sẵn sàng để nguyxn deploy ở FAM-05.
- **Đầu vào:** `files/week2-prep/week2-checklist.md` (Buổi 2), `files/week2-prep/gemini-extraction-prompt.md` (prompt + JSON schema + bảng ánh xạ cột), schema 6 bảng.
- **Đầu ra:** thư mục `supabase/functions/parse-lab/` trong repo (nhánh `feat/parse-lab`), gồm code + README ngắn cách deploy/đặt secret; không chứa key thật.
- **Các bước:**
  1. Nhận `lab_result_id` + JWT; kiểm tra người gọi thuộc gia đình của bản ghi (không tin `family_id` client gửi).
  2. Đổi trạng thái `pending → processing`; tải file từ bucket `lab-results` bằng service role **chỉ trong Edge Function**.
  3. Gọi Gemini với prompt + schema; **tắt prompt cache** (`cache_control.mode = off`) theo ghi chú chi phí trong checklist tuần 2.
  4. Kiểm tra JSON theo schema + kiểm tra bổ sung (ngày thật, đúng một trong `value_numeric`/`value_text`, `indicators` rỗng thì `failed`).
  5. Hợp lệ → lưu nháp `lab_indicators`, ghi `ai_summary`, `lab_date`, trạng thái `ready`. Lỗi/timeout/JSON hỏng → `failed` + lý do ngắn, không ghi nội dung phiếu vào log.
  6. Tuyệt đối không chuyển `verified` trong ticket này; không đưa thông tin định danh vào JSON/log.
- **Tiêu chí nghiệm thu:** code xử lý đủ 4 nhánh (hợp lệ, JSON hỏng, file không phải phiếu, người gọi không thuộc gia đình); khóa Gemini đọc từ secret/env của Edge Function, không hard-code; `family_id`/`member_id` lấy từ bản ghi `lab_results`, không lấy từ JSON AI.
- **Kiểm chứng:** Agent B chạy type-check/lint trong môi trường của nó và dán output; Agent A đọc diff đối chiếu checklist. Ghi rõ phần chưa test được vì chưa deploy.
- **Phụ thuộc:** FAM-03 (trạng thái `failed` phải tồn tại trước khi test thật; viết code có thể bắt đầu song song). **Chặn:** FAM-05.
- **Ước lượng:** 1–2 buổi tối.

#### FAM-05 — Tạo Gemini key, đặt secret, deploy + test `parse-lab` bằng phiếu mẫu

- **Owner:** nguyxn (Agent A hướng dẫn, Agent B sửa lỗi nếu phát sinh)
- **Mục tiêu:** `parse-lab` chạy thật trên Supabase với phiếu mẫu ẩn danh.
- **Đầu vào:** code FAM-04 đã merge; 3–5 phiếu mẫu đã ẩn danh (gồm phiếu rõ, phiếu mờ/nghiêng, 1 file không phải phiếu xét nghiệm).
- **Đầu ra:** Edge Function đã deploy; kết quả test từng phiếu mẫu (trạng thái cuối + số chỉ số đúng/sai); ghi chú lỗi trích xuất để cải tiến prompt.
- **Các bước:**
  1. nguyxn tạo Gemini API key trong Google AI Studio, lưu trình quản lý mật khẩu.
  2. Đặt secret: Dashboard > Edge Functions > Secrets, hoặc `supabase secrets set GEMINI_API_KEY=...` — **không dán key vào chat, code hay `.env` Flutter**.
  3. Deploy `parse-lab` (Dashboard hoặc Supabase CLI) — chỉ khi nguyxn duyệt deploy này.
  4. Tạo tay 1 bản ghi `lab_results` + upload tay file mẫu lên bucket; gọi hàm qua Dashboard Invoke hoặc curl kèm JWT test.
  5. Lặp lại với phiếu mờ và file không phải phiếu; kiểm tra nhánh `failed`.
- **Tiêu chí nghiệm thu:** phiếu rõ → `ready` + chỉ số nháp khớp phiếu; phiếu mờ/file sai → `failed`, không treo ở `processing`; key không xuất hiện trong repo/client/log.
- **Kiểm chứng:** ảnh chụp trạng thái `lab_results` + `lab_indicators` trong Table Editor cho từng phiếu mẫu; bảng đếm đúng/sai chỉ số.
- **Phụ thuộc:** FAM-03, FAM-04, quyết định B4. **Chặn:** FAM-08.
- **Ước lượng:** 1 buổi tối.

#### FAM-06 — Màn hình upload PDF/ảnh trong Flutter

- **Owner:** Agent B (nguyxn chạy thử trên laptop, Agent A review)
- **Mục tiêu:** từ app thật, chọn thành viên + file, upload lên bucket Private, tạo bản ghi `pending`, gọi `parse-lab`, thấy trạng thái chuyển.
- **Đầu vào:** app đã chạy được ở FAM-01; `parse-lab` đã deploy ở FAM-05; checklist tuần 2 Buổi 3.
- **Đầu ra:** code Flutter trên nhánh `feat/lab-upload`: chọn file PDF/JPG/PNG tối đa 20 MB, chọn thành viên, upload theo đường dẫn `<family_id>/<member_id>/<lab_result_id>.<đuôi>`, danh sách tài liệu theo thành viên với trạng thái đang xử lý/chờ xác nhận/đã lưu/lỗi + nút thử lại hoặc nhập tay khi `failed`.
- **Các bước:** thêm package chọn file (ghi rõ package + lý do trong PR) → luồng upload → tạo dòng `lab_results` (`pending`, `file_path`, `file_name`, `uploaded_by`) → gọi Edge Function → hiển thị trạng thái không chặn người dùng chờ → xử lý mất mạng giữa chừng (báo lỗi rõ, không để bản ghi rác `processing` vĩnh viễn).
- **Tiêu chí nghiệm thu:** upload phiếu mẫu từ app lên được bucket; Dashboard thấy dòng `lab_results` tương ứng; trạng thái đi `pending → processing → ready` (hoặc `failed` với file hỏng) không cần can thiệp tay; viewer không upload được (nếu migration v2 đã chạy).
- **Kiểm chứng:** Agent B dán output `flutter analyze` + test nếu có; nguyxn chạy `flutter run`, chụp màn hình + ảnh Dashboard. Chưa có bằng chứng chạy thật thì ticket chưa xong.
- **Phụ thuộc:** FAM-01, FAM-05. **Chặn:** FAM-07, FAM-08.
- **Ước lượng:** 1–2 buổi tối.

#### FAM-07 — Màn hình xác nhận chỉ số AI trích xuất

- **Owner:** Agent B (nguyxn chạy thử, Agent A review)
- **Mục tiêu:** người dùng xem/sửa/xóa/thêm chỉ số nháp, xác nhận mới thành dữ liệu chính thức.
- **Đầu vào:** luồng upload FAM-06; prompt/schema Gemini (trường `confidence < 0.8` phải đánh dấu nổi bật; schema tuần 1 chưa có cột `confidence` nên chỉ dùng ở màn hình này).
- **Đầu ra:** code Flutter trên nhánh `feat/lab-confirm`: danh sách chỉ số (tên, giá trị, đơn vị, khoảng tham chiếu, cờ bất thường, `explanation_vi` + disclaimer), sửa mọi trường, sửa `lab_date`, nút Xác nhận / Hủy.
- **Các bước:** tải bản nháp `ready` → hiển thị + đánh dấu độ tin cậy thấp → sửa/xóa/thêm → Xác nhận: cập nhật `lab_indicators` theo bản đã sửa, chuyển `lab_results.status='verified'` → Hủy: giữ nguyên `ready`, không mất dữ liệu.
- **Tiêu chí nghiệm thu:** chỉ sau Xác nhận mới có `verified`; hủy không mất nháp; disclaimer "chỉ tham khảo, không thay chẩn đoán của bác sĩ" hiện rõ; chữ lớn, tương phản cao theo nguyên tắc UX người lớn tuổi (PRD Mục 12).
- **Kiểm chứng:** output analyze/test của Agent B + ảnh chụp màn hình xác nhận trước/sau khi bấm, ảnh trạng thái trong Dashboard.
- **Phụ thuộc:** FAM-06. **Chặn:** FAM-08.
- **Ước lượng:** 1–2 buổi tối.

#### FAM-08 — Kiểm thử đầu-cuối tuần 2 + đo độ chính xác AI

- **Owner:** nguyxn chạy, Agent A soạn bảng đo + tổng kết (Agent B sửa lỗi phát sinh qua ticket riêng)
- **Mục tiêu:** trọn luồng upload → trích xuất → xác nhận → `verified` chạy trên app thật, đạt mốc KPI trích xuất ≥90%.
- **Đầu vào:** FAM-05, FAM-06, FAM-07; bộ phiếu mẫu ẩn danh.
- **Đầu ra:** bảng kết quả từng phiếu (tổng chỉ số, đúng, sai số, sai đơn vị, thiếu, thừa); danh sách lỗi AI + đề xuất sửa prompt; dữ liệu test đã dọn.
- **Các bước kiểm thử tối thiểu:** phiếu rõ nét; phiếu mờ/hỏng → `failed` + gợi ý nhập tay, không crash; tài khoản gia đình khác không xem được file/chỉ số và không gọi được `parse-lab` cho bản ghi của gia đình kia; viewer xem được nhưng không upload/sửa/xóa; mất mạng giữa upload báo lỗi rõ.
- **Tiêu chí nghiệm thu:** độ chính xác ≥90% trên phiếu rõ; mọi trường hợp lỗi có hành vi rõ ràng, không treo/lưu sai lặng lẽ; không `explanation_vi` nào chứa chẩn đoán/kê đơn; không thông tin định danh lọt vào JSON/log.
- **Kiểm chứng:** bảng đo + ảnh chụp trạng thái từng ca; Agent A đối chiếu với KPI PRD, ghi rõ phiếu nào chưa đạt và vì sao.
- **Phụ thuộc:** FAM-05, FAM-06, FAM-07. **Chặn:** tuần 3 (dữ liệu `verified` là đầu vào biểu đồ).
- **Ước lượng:** 1 buổi tối.


### Tuần 3 — Biểu đồ xu hướng + timeline thành viên

#### FAM-09 — Lớp dữ liệu biểu đồ xu hướng (truy vấn + chuẩn hóa tên chỉ số)

- **Owner:** Agent B (Agent A review)
- **Mục tiêu:** lấy đúng chuỗi giá trị theo thời gian của một chỉ số cho một thành viên, chỉ từ dữ liệu đã `verified`.
- **Đầu vào:** bảng `lab_indicators` + `lab_results` (`lab_date`, `status`); ghi chú nhất quán `indicator_name` trong `gemini-extraction-prompt.md`.
- **Đầu ra:** code truy vấn/nhóm dữ liệu trên nhánh `feat/trend-data` + test đơn vị với dữ liệu mẫu tự tạo (không dùng dữ liệu thật).
- **Các bước:** truy vấn theo `member_id` + `indicator_name`, join `lab_results` lấy `lab_date`, chỉ lấy `status='verified'` và `deleted_at is null` (nếu migration v2 đã chạy) → sắp xếp theo ngày → xử lý chỉ số dạng chữ (`value_numeric` null) thì không vẽ điểm số → cảnh báo khi cùng tên chỉ số nhưng khác `unit` (không tự quy đổi đơn vị).
- **Tiêu chí nghiệm thu:** test mẫu cho ra đúng thứ tự ngày, đúng giá trị; bản nháp `ready`/`failed` không lọt vào biểu đồ; khác đơn vị thì tách chuỗi hoặc cảnh báo rõ, không trộn lặng lẽ.
- **Kiểm chứng:** output test của Agent B dán nguyên văn; Agent A đọc ca test đối chiếu tiêu chí.
- **Phụ thuộc:** FAM-08. **Chặn:** FAM-10.
- **Ước lượng:** 1 buổi tối.

#### FAM-10 — Màn hình biểu đồ xu hướng + timeline thành viên

- **Owner:** Agent B (nguyxn chạy thử, Agent A review UX)
- **Mục tiêu:** người con nhìn được chỉ số của bố/mẹ thay đổi thế nào qua các lần xét nghiệm, chữ lớn dễ đọc.
- **Đầu vào:** lớp dữ liệu FAM-09; nguyên tắc UX PRD Mục 12 (7 màn hình, chữ lớn, tương phản cao).
- **Đầu ra:** code Flutter trên nhánh `feat/trend-chart`: chọn thành viên → danh sách chỉ số có dữ liệu → biểu đồ đường theo `lab_date` kèm khoảng tham chiếu, điểm bất thường đánh dấu; timeline tài liệu theo thành viên.
- **Các bước:** chọn thư viện vẽ biểu đồ (ghi lý do + giấy phép trong PR) → màn hình biểu đồ → trạng thái rỗng (chưa có phiếu `verified`) hướng dẫn upload → chạm điểm dữ liệu xem giá trị/ngày/đơn vị + `explanation_vi`.
- **Tiêu chí nghiệm thu:** dữ liệu mẫu 3 lần xét nghiệm vẽ đúng 3 điểm đúng thứ tự; trạng thái rỗng không crash; không hiển thị giá trị chỉ số trên thông báo/màn hình khóa.
- **Kiểm chứng:** output analyze/test + ảnh chụp màn hình biểu đồ và trạng thái rỗng từ laptop nguyxn.
- **Phụ thuộc:** FAM-09. **Chặn:** beta tuần 6 (tính năng P0 phải đủ).
- **Ước lượng:** 1–2 buổi tối.

### Tuần 4 — Thuốc + nhắc thuốc/tái khám

#### FAM-11 — Quản lý thuốc theo thành viên (CRUD)

- **Owner:** Agent B (nguyxn chạy thử, Agent A review)
- **Mục tiêu:** thêm/sửa/xóa mềm thuốc đang dùng của từng thành viên.
- **Đầu vào:** bảng `medications` (`family_id`, `member_id`, `name`, `dosage`, `frequency`, `start_date`, `end_date`, `notes`); RLS writer/viewer nếu migration v2 đã chạy.
- **Đầu ra:** code Flutter trên nhánh `feat/medications`: danh sách thuốc theo thành viên, form thêm/sửa, xóa mềm (`deleted_at`) nếu cột đã có, nếu chưa có migration thì ghi rõ đang xóa cứng và việc cần làm sau.
- **Các bước:** danh sách → form với kiểm tra bắt buộc (tên thuốc, thành viên) → lưu → viewer chỉ xem, không sửa được.
- **Tiêu chí nghiệm thu:** CRUD chạy với dữ liệu mẫu; viewer bị từ chối ghi ở tầng RLS chứ không chỉ ẩn nút; thuốc đã xóa mềm không hiện trong danh sách.
- **Kiểm chứng:** output analyze/test + ảnh chụp app + ảnh dòng `medications` trong Dashboard.
- **Phụ thuộc:** FAM-01; FAM-03 cho xóa mềm/viewer. **Chặn:** FAM-12.
- **Ước lượng:** 1 buổi tối.

#### FAM-12 — Nhắc thuốc/tái khám bằng thông báo cục bộ

- **Owner:** Agent B (nguyxn chạy thử trên thiết bị/emulator, Agent A review)
- **Mục tiêu:** tạo nhắc `medication`/`reexam`, thiết bị báo đúng giờ, không lộ chỉ số sức khỏe trên thông báo.
- **Đầu vào:** bảng `reminders` (`type`, `title`, `remind_at`, `repeat_rule` once/daily/weekly, `is_active`, `medication_id` tùy chọn); PRD: MVP dùng thông báo cục bộ, đẩy qua Supabase chưa chốt.
- **Đầu ra:** code Flutter trên nhánh `feat/reminders`: CRUD nhắc, đặt/hủy thông báo cục bộ đồng bộ với `remind_at`/`repeat_rule`/`is_active`, xin quyền thông báo đúng lúc.
- **Các bước:** chọn package thông báo cục bộ (ghi lý do trong PR) → tạo/sửa/tắt nhắc thì đặt lại lịch tương ứng → nội dung thông báo chỉ có tiêu đề nhắc, không có giá trị chỉ số → xử lý khi người dùng từ chối quyền thông báo (báo rõ, app vẫn dùng được).
- **Tiêu chí nghiệm thu:** nhắc test 1 phút sau báo đúng; tắt nhắc thì không báo nữa; nhắc daily lặp đúng; từ chối quyền không crash.
- **Kiểm chứng:** ảnh/video chụp thông báo trên thiết bị của nguyxn + output analyze/test của Agent B. Agent không tự khẳng định thông báo đã báo nếu chưa có bằng chứng thiết bị.
- **Phụ thuộc:** FAM-11. **Chặn:** beta tuần 6.
- **Ước lượng:** 1–2 buổi tối.

### Tuần 5 — Chia sẻ gia đình, Owner/Viewer, consent/disclaimer

#### FAM-13 — Chia sẻ gia đình + quản lý vai trò Owner/Member/Viewer trong app

- **Owner:** Agent B (Agent A review RLS, nguyxn test 2 tài khoản)
- **Mục tiêu:** owner mời được người nhà vào gia đình với vai trò rõ ràng; viewer chỉ đọc thật ở tầng dữ liệu.
- **Đầu vào:** migration v2 đã chạy + đã vá (FAM-02, FAM-03): cột `role`, `is_family_writer()`, `is_family_owner()`, trigger chặn tự nâng quyền.
- **Đầu ra:** code Flutter trên nhánh `feat/family-sharing`: danh sách thành viên + vai trò, owner đổi vai trò/xóa mềm thành viên, luồng mời (cách mời cụ thể — email/mã mời — phải được nguyxn chốt trong ticket trước khi code; ghi quyết định vào PR).
- **Các bước:** chốt cách mời với nguyxn → UI quản lý thành viên → mọi thao tác ghi đi qua RLS, app chỉ ẩn nút theo vai trò để đỡ rối → xóa mềm thành viên phải thu hồi quyền thật (kiểm chứng lại lỗ hổng 1 đã vá).
- **Tiêu chí nghiệm thu:** viewer đọc được, ghi bị RLS từ chối; member không tạo owner, không đổi `user_id`, không xóa owner được; thành viên đã xóa mềm không truy cập được nữa; owner vẫn toàn quyền.
- **Kiểm chứng:** bảng test 2–3 tài khoản (owner/member/viewer/người ngoài) với ảnh chụp kết quả từng thao tác; Agent A đối chiếu với 4 ca RLS ở mục 2.9.
- **Phụ thuộc:** FAM-03. **Chặn:** FAM-15, beta tuần 6.
- **Ước lượng:** 2 buổi tối.

#### FAM-14 — Consent, disclaimer, riêng tư và xóa dữ liệu

- **Owner:** Agent A soạn nội dung, Agent B đưa vào app (nguyxn duyệt nội dung)
- **Mục tiêu:** trước lần upload đầu tiên người dùng hiểu dữ liệu lưu ở đâu, AI xử lý thế nào, ai xem được, cách xóa — đúng PRD Mục 13.
- **Đầu vào:** PRD Mục 13; thực tế triển khai: dữ liệu lưu Supabase Singapore, bucket Private, Gemini xử lý file qua Edge Function, khóa chỉ ở server.
- **Đầu ra:** văn bản consent/disclaimer/chính sách riêng tư tiếng Việt dễ hiểu (`docs/consent-privacy.md` trong repo) + màn hình consent trong app trên nhánh `feat/consent` + luồng xóa tài liệu/tài khoản theo khả năng schema hiện có (ghi rõ phần nào xóa mềm, phần nào xóa cứng file trong bucket).
- **Các bước:** Agent A soạn → nguyxn duyệt từng câu cam kết → Agent B làm màn hình, chặn upload khi chưa đồng ý → disclaimer hiện ở màn hình xác nhận và chi tiết chỉ số → analytics (nếu có) chỉ sự kiện ẩn danh, tuyệt đối không gửi giá trị chỉ số/tên thành viên.
- **Tiêu chí nghiệm thu:** chưa đồng ý thì không upload được; nội dung khớp đúng thực tế kỹ thuật, không hứa điều chưa làm; xóa tài liệu thì file trong bucket và chỉ số liên quan xử lý đúng như văn bản đã ghi.
- **Kiểm chứng:** ảnh chụp màn hình consent/disclaimer; Agent A rà soát văn bản đối chiếu code; nguyxn duyệt nội dung trước merge.
- **Phụ thuộc:** FAM-06 (điểm chặn upload), FAM-13 nếu văn bản nhắc vai trò. **Chặn:** beta tuần 6 — không mời gia đình thật khi chưa có consent.
- **Ước lượng:** 1–2 buổi tối.

#### FAM-15 — Rà soát bảo mật trước beta (RLS + Storage theo family_id)

- **Owner:** Agent A rà soát, Agent B sửa, nguyxn chạy kiểm thử tay
- **Mục tiêu:** đóng các điểm hoãn đã biết trước khi có dữ liệu gia đình thật.
- **Đầu vào:** schema + migration đã chạy, `migration-v2-security-review.md`, quy ước đường dẫn file `<family_id>/<member_id>/<lab_result_id>`.
- **Đầu ra:** báo cáo rà soát `docs/pre-beta-security-review.md` + SQL vá Storage policy theo `family_id` + vai trò (viewer không upload/xóa file) dạng nháp để nguyxn duyệt rồi tự chạy; danh sách ca kiểm thử tay đã đạt/chưa đạt.
- **Các bước:** rà soát mọi policy 6 bảng + Storage → soạn SQL siết Storage → kiểm thử tay: người ngoài, viewer, thành viên đã xóa mềm, owner tự nâng plan → ghi kết quả thật, không ghi "đạt" khi chưa chạy.
- **Tiêu chí nghiệm thu:** 4 nhóm tài khoản ở mục 2.9 đều đúng kỳ vọng trên cả bảng và Storage; không còn policy "chỉ cần đăng nhập là đọc/ghi mọi file" nếu đã siết xong, hoặc ghi rõ rủi ro còn lại + quyết định của nguyxn.
- **Kiểm chứng:** ảnh chụp kết quả từng ca kiểm thử tay + SQL đã chạy; Agent A ký nhận từng ca.
- **Phụ thuộc:** FAM-03, FAM-13. **Chặn:** FAM-18 (mời beta).
- **Ước lượng:** 1–2 buổi tối.

### Tuần 6 — Beta 10 gia đình

#### FAM-16 — Xác nhận giả định + gửi tin tuyển phỏng vấn/beta

- **Owner:** nguyxn (Agent A chuẩn bị bản cuối)
- **Mục tiêu:** tin tuyển được gửi thật với cam kết đúng khả năng chi trả/thời gian.
- **Đầu vào:** `files/recruitment/recruitment-messages.md`, Google Form sàng lọc, kịch bản phỏng vấn.
- **Đầu ra:** quyết định ghi rõ: quà 100.000đ có/không/bao nhiêu, beta 2 tuần có/không; danh sách nơi đã đăng/đã gửi + ngày gửi (nguyxn tự ghi, không ghi thông tin cá nhân của người được mời vào repo).
- **Các bước:** nguyxn chốt giả định B2 → Agent A sửa tin nhắn khớp quyết định → nguyxn tự gửi/đăng → theo dõi form, chấm sàng lọc 6/8 với S2/S3/S4/S5 bắt buộc → dùng tin tiếp nối 3a/3b/3c trong file tuyển.
- **Tiêu chí nghiệm thu:** mọi con số trong tin đã gửi đều là cam kết nguyxn xác nhận; cơ cấu hướng tới 3 con ở xa / 3 sống cùng-gần / 2 bệnh nặng-nhiều bệnh / 2 mới phát hiện.
- **Kiểm chứng:** nguyxn báo số form nhận được + số đạt sàng lọc (không gửi dữ liệu cá nhân của ứng viên vào chat/repo).
- **Phụ thuộc:** B2. **Chặn:** FAM-17.
- **Ước lượng:** 1 buổi tối gửi + rải rác trả lời form.

#### FAM-17 — Phỏng vấn 10 gia đình + tổng hợp kết luận Go/Pivot/No-Go

- **Owner:** nguyxn phỏng vấn, Agent A tổng hợp (không ai thay nguyxn nói chuyện với gia đình)
- **Mục tiêu:** kiểm chứng giả thuyết sản phẩm bằng hành vi thật trong quá khứ, không phải ý kiến khen.
- **Đầu vào:** kịch bản phỏng vấn 60 phút (`files/famcare-interview-script-10-families/`), danh sách đạt sàng lọc từ FAM-16.
- **Đầu ra:** ghi chú từng buổi (lưu riêng tư ngoài repo public), bảng chấm giả thuyết H1–H5 theo kịch bản, bản tổng hợp kết luận Go/Pivot/No-Go + thay đổi phạm vi nếu pivot.
- **Các bước:** hẹn lịch → phỏng vấn theo kịch bản, hỏi hành vi quá khứ, câu giá 49.000đ/tháng chỉ hỏi cuối buổi → chấm điểm ngay sau mỗi buổi → đủ 10 buổi thì tổng hợp theo quy tắc đã ghi trong kịch bản.
- **Tiêu chí nghiệm thu:** đủ 10 buổi hoặc ghi rõ vì sao dừng sớm; mỗi giả thuyết có điểm + bằng chứng trích từ ghi chú; kết luận có quyết định của nguyxn.
- **Kiểm chứng:** Agent A đối chiếu bảng chấm với ghi chú; không đưa thông tin định danh gia đình vào repo/chat.
- **Phụ thuộc:** FAM-16. Có thể chạy song song tuần 2–5, không cần chờ app xong.
- **Ước lượng:** 10 buổi × 60 phút + 1 buổi tổng hợp.

#### FAM-18 — Đóng gói bản beta + mời 10 gia đình dùng thử

- **Owner:** Agent B chuẩn bị bản build, nguyxn duyệt + gửi lời mời (Agent A soạn hướng dẫn beta)
- **Mục tiêu:** 10 gia đình beta cài và dùng được trọn luồng P0 trong 2 tuần.
- **Đầu vào:** FAM-08, FAM-10, FAM-12, FAM-13, FAM-14, FAM-15 đều đạt; danh sách gia đình đồng ý beta từ FAM-17.
- **Đầu ra:** bản build beta (kênh phân phối do nguyxn chốt: APK trực tiếp/TestFlight — ghi quyết định + giới hạn của kênh vào tài liệu), hướng dẫn cài + dùng tiếng Việt ngắn, form/kênh góp ý, lịch 2 buổi góp ý 15 phút nếu giả định beta được xác nhận.
- **Các bước:** đóng băng tính năng → build → nguyxn tự cài thử trên máy sạch, đi trọn luồng đăng nhập → upload → xác nhận → biểu đồ → nhắc → mới gửi lời mời → theo dõi lỗi/crash và retention tuần 2.
- **Tiêu chí nghiệm thu:** nguyxn cài + dùng trọn luồng trên máy thật trước khi mời; hướng dẫn không hứa tính năng chưa có; có cách gia đình báo lỗi và rút lui/xóa dữ liệu.
- **Kiểm chứng:** ảnh chụp bản build chạy trên máy thật + checklist cài thử đã tick; số gia đình kích hoạt thật do nguyxn báo.
- **Phụ thuộc:** FAM-15, FAM-17. **Chặn:** FAM-19.
- **Ước lượng:** 2 buổi tối + 2 tuần beta.

#### FAM-19 — Sprint sửa lỗi beta + đo KPI + quyết định bước tiếp

- **Owner:** Agent B sửa lỗi, Agent A tổng hợp KPI, nguyxn quyết định
- **Mục tiêu:** sửa lỗi chặn dùng trước, đo đúng 3 KPI PRD, chốt đi tiếp/pivot/dừng.
- **Đầu vào:** góp ý + lỗi từ FAM-18, số liệu kích hoạt/retention, độ chính xác AI đo ở FAM-08 và trong beta.
- **Đầu ra:** các PR sửa lỗi theo từng ticket nhỏ (không gộp), bảng KPI: số gia đình beta thật, độ chính xác AI, retention tuần 2; bản đề xuất bước tiếp (làm tiếp P1 nào, đổi giá, hay dừng) để nguyxn quyết.
- **Các bước:** phân loại lỗi chặn/không chặn → sửa lỗi chặn trước → đo KPI bằng số thật, thiếu số thì ghi "chưa đo được" → họp quyết định với nguyxn.
- **Tiêu chí nghiệm thu:** không còn lỗi chặn luồng P0 chưa có kế hoạch; bảng KPI ghi nguồn số liệu; quyết định cuối do nguyxn ghi rõ.
- **Kiểm chứng:** PR đã merge kèm bằng chứng sửa; bảng KPI đối chiếu được với dữ liệu Dashboard/form góp ý.
- **Phụ thuộc:** FAM-18.
- **Ước lượng:** 2–3 buổi tối + thời gian beta.

### Tuyến song song

#### FAM-20 — (Tùy chọn) Mirror GitLab chạy CI + quét bảo mật trước khi hết trial

- **Owner:** Agent A chuẩn bị cấu hình, nguyxn tạo project/mirror trên GitLab
- **Mục tiêu:** tận dụng GitLab Ultimate trial (hết khoảng đầu 01/2027) để quét secret/dependency/code một lượt, GitHub vẫn là repo chính.
- **Đầu vào:** repo `biennc/famcare`; quyết định cũ: chưa dùng vội, xong tuần 1 rồi tính — ticket này chỉ mở khi nguyxn đổi quyết định hoặc tuần 1 đã xong.
- **Đầu ra:** file cấu hình CI (`.gitlab-ci.yml`) trên nhánh `chore/gitlab-ci` gồm job kiểm tra secret + quét dependency + `flutter analyze`/test nếu runner có Flutter; báo cáo kết quả quét lưu `docs/gitlab-security-scan.md`.
- **Các bước:** nguyxn tạo project GitLab + mirror từ GitHub → Agent A soạn CI → chạy quét → xử lý cảnh báo thật (secret lọt thì thu hồi key trước, không chỉ xóa commit) → ghi rõ phần nào tắt khi hết trial.
- **Tiêu chí nghiệm thu:** quét chạy xong có báo cáo; không xây quy trình chỉ sống nhờ Ultimate; hết trial repo GitHub không bị ảnh hưởng.
- **Kiểm chứng:** link/ảnh pipeline + báo cáo quét; Agent A đối chiếu cảnh báo với code thật.
- **Phụ thuộc:** FAM-01 (xong tuần 1) hoặc quyết định mới của nguyxn; hạn cứng: trước khi trial hết đầu 01/2027.
- **Ước lượng:** 1 buổi tối.

#### FAM-21 — Tài liệu sống + keep-alive Supabase hằng tuần

- **Owner:** Agent A (nguyxn mở Dashboard/app 1–2 lần/tuần)
- **Mục tiêu:** tài liệu luôn khớp thực tế; project Supabase miễn phí không bị pause sau 1 tuần không hoạt động.
- **Đầu vào:** trạng thái thật sau mỗi ticket; PRD v1.2; các checklist tuần.
- **Đầu ra:** cập nhật checklist/PRD outline sau mỗi mốc; ghi chú ngày kiểm tra keep-alive gần nhất.
- **Các bước:** mỗi tuần mở Dashboard hoặc app 1–2 lần (đăng nhập + mở Home là đủ) → sau mỗi ticket xong, Agent A cập nhật mục 1 của tài liệu này + checklist liên quan → thay đổi phạm vi/giá/lộ trình phải qua nguyxn duyệt và ghi vào lịch sử phiên bản PRD.
- **Tiêu chí nghiệm thu:** không tài liệu nào ghi "đã xong" cho việc chưa có bằng chứng; project không bị pause vì quên mở.
- **Kiểm chứng:** ngày mở Dashboard gần nhất do nguyxn báo; diff tài liệu trình nguyxn duyệt trước commit.
- **Phụ thuộc:** chạy xuyên suốt. **Chặn:** không.
- **Ước lượng:** 15 phút/tuần.

#### FAM-22 — Rà soát cuối tuần + cập nhật kế hoạch ticket

- **Owner:** Agent A + nguyxn (15–30 phút)
- **Mục tiêu:** kế hoạch luôn là sự thật, không thành tài liệu chết.
- **Đầu vào:** ticket đã xong/chưa xong trong tuần, bằng chứng nghiệm thu, blocker mới.
- **Đầu ra:** mục 1 + trạng thái từng ticket trong tài liệu này được cập nhật; ticket tuần sau được chọn rõ owner.
- **Các bước:** đối chiếu bằng chứng từng ticket → đóng ticket đủ tiêu chí, mở lại ticket thiếu bằng chứng → chọn 2–3 ticket tuần sau → ghi quyết định mới (nếu có) vào mục 1.4/1.5.
- **Tiêu chí nghiệm thu:** mọi ticket ghi "xong" đều có bằng chứng kiểm chứng đi kèm; không ticket nào bị chặn mà không ghi người gỡ chặn.
- **Kiểm chứng:** diff cập nhật kế hoạch trình nguyxn xem.
- **Phụ thuộc:** chạy cuối mỗi tuần.
- **Ước lượng:** 30 phút/tuần.

### Thứ tự làm đề xuất (đường găng)

```text
FAM-02 (quyết định vá migration) ──> FAM-03 (chạy migration)
FAM-01 (Flutter/Auth) ──> FAM-06 ──> FAM-07 ──> FAM-08 ──> FAM-09 ──> FAM-10
FAM-04 (parse-lab code) ──> FAM-05 (deploy + test) ────────┘
FAM-11 ──> FAM-12          FAM-13 ──> FAM-15 ──> FAM-18 ──> FAM-19
FAM-16 ──> FAM-17 (song song, không chờ app)      FAM-14 trước FAM-18
FAM-20 tùy chọn trước đầu 01/2027 · FAM-21, FAM-22 chạy xuyên suốt
```

Việc làm được ngay không cần chờ Flutter: FAM-02, FAM-04 (viết code),
FAM-16/FAM-17 (nếu đã xác nhận giả định), FAM-21, FAM-22.


---

## 5. Quy trình bàn giao giữa các agent

### 5.1 nguyxn giao việc cho Agent B

1. Chọn **một** ticket (ví dụ `FAM-04`). Kiểm tra mục "Phụ thuộc" đã xong
   chưa; chưa xong thì chọn ticket khác ở đường không bị chặn.
2. Copy mẫu prompt ở mục 6, điền mã ticket, đính kèm toàn bộ ticket đó +
   các file ghi ở mục "Đầu vào" (hoặc chỉ vào file trong repo
   `biennc/famcare` nếu Agent B truy cập được GitHub).
3. Nói rõ nhánh cần tạo và nhắc lại: **không push `main`, không merge,
   không deploy** — chỉ trả diff/PR để duyệt.
4. Nhận kết quả theo mẫu mục 5.3, chuyển cho Agent A (Mu Sẻ) review trước
   khi merge. Không merge chỉ vì Agent B nói "đã xong".

### 5.2 Nhánh, commit, PR

- Nhánh: `feat/<ticket>-<mô-tả-ngắn>`, `fix/<ticket>-<mô-tả-ngắn>`,
  `docs/<ticket>-<mô-tả-ngắn>`, `chore/<ticket>-<mô-tả-ngắn>`.
  Ví dụ: `feat/fam-04-parse-lab`, `fix/fam-02-migration-v2-rls`.
- Commit message tiếng Anh, dạng `feat: ...`, `fix: ...`, `docs: ...`,
  nhắc mã ticket khi hữu ích. Ví dụ:
  `feat: add parse-lab Edge Function for lab extraction (FAM-04)`.
- PR title/description tiếng Anh, gồm: ticket nào, đổi gì, đã kiểm chứng
  bằng lệnh nào + output, phần nào chưa kiểm chứng, ảnh chụp nếu có UI.
- Một ticket = một PR. PR quá lớn thì tách ticket trước khi code tiếp.
- **Không ai push thẳng `main`, không ai tự merge.** nguyxn duyệt merge
  từng PR cụ thể; deploy (Edge Function, bản beta) duyệt riêng từng lần.

### 5.3 Agent B phải trả lại gì

```text
Ticket: FAM-XX — <tên ticket>
Nhánh: feat/fam-xx-...
File đã đổi: <danh sách, kèm dòng +/- nếu có>
Tóm tắt thay đổi: <3-5 dòng>
Đã kiểm chứng:
  - Lệnh: <lệnh chính xác>
    Output: <dán nguyên văn phần quan trọng>
  - <ảnh chụp / kết quả kiểm thử tay nếu ticket yêu cầu>
Chưa kiểm chứng: <phần nào, vì sao — ví dụ chưa chạy Flutter thật>
Rủi ro / điểm cần người duyệt chú ý: <...>
Secret check: đã grep diff, không có .env/key thật (ghi lệnh đã chạy)
```

Thiếu mục "Chưa kiểm chứng" hoặc output kiểm tra thì coi như chưa bàn giao
xong, Agent A trả lại bổ sung.

### 5.4 Agent A review thế nào

1. Đọc diff toàn bộ, đối chiếu từng tiêu chí nghiệm thu của ticket.
2. Grep secret trong diff (`.env`, `eyJ`, `GEMINI_API_KEY=`, service role).
3. Kiểm tra luật mục 2: phạm vi P0, AI không chẩn đoán, RLS không bị nới,
   không code/dữ liệu HeySheep/Pathomics.
4. Kiểm tra bằng chứng: output có thật không, có khớp tiêu chí không, phần
   chưa kiểm chứng có được ghi rõ không.
5. Kết luận một trong ba: **đạt** (đề xuất nguyxn merge), **cần sửa** (liệt
   kê điểm sửa cụ thể, trả Agent B), **chưa đủ bằng chứng** (nêu đúng bằng
   chứng còn thiếu, thường là ảnh chạy thật từ laptop nguyxn).
6. Chỉ sau khi nguyxn duyệt merge mới merge; sau merge Agent A cập nhật
   trạng thái ticket (FAM-22).

### 5.5 Khi agent bị kẹt

- Kẹt vì thiếu quyết định sản phẩm, thiếu key/quyền, hoặc ticket mâu thuẫn
  tài liệu: dừng, ghi rõ câu hỏi + 2–3 phương án + hệ quả từng phương án,
  chờ nguyxn chọn. Không tự đoán rồi làm tiếp phần phụ thuộc quyết định đó.
- Kẹt kỹ thuật quá 1 buổi tối: trả lại những gì đã thử (lệnh + lỗi nguyên
  văn), đề xuất hướng khác; Agent A/nguyxn quyết định đổi hướng hay tách
  ticket nhỏ hơn.

---

## 6. Mẫu prompt copy giao cho Agent B

Copy nguyên khối dưới đây, thay phần trong `[ ]`, đính kèm ticket tương ứng
ở mục 4 và các file đầu vào của ticket đó.

```text
Bạn là Agent B thực thi một ticket của dự án FamCare - Sổ Sức Khỏe Gia Đình.
Trả lời tôi bằng tiếng Việt. Commit message và PR viết bằng tiếng Anh.

DỰ ÁN
- FamCare: con 25-35 tuổi quản lý hồ sơ sức khỏe cho bố/mẹ bệnh mãn tính:
  lưu kết quả xét nghiệm, AI giải thích chỉ số bằng tiếng Việt, biểu đồ xu
  hướng, nhắc thuốc/tái khám, chia sẻ trong gia đình.
- Stack: Flutter + Supabase (Postgres, Auth, Storage, Edge Functions
  Deno/TypeScript) + Gemini. Chỉ 7 tính năng P0; không chẩn đoán, không chat
  bác sĩ, không đặt lịch khám, không thanh toán thật trong MVP.
- Repo: biennc/famcare (public). Commit hiện có: 3f1c8da (tuần 1 schema +
  Flutter starter), ed1436c (sửa schema), b59daa6 (chuẩn bị tuần 2).
- PRD hiện hành v1.2 (Supabase). KPI: 10 gia đình beta, AI trích xuất
  chính xác >90%, retention tuần 2 đạt 30%.

TRẠNG THÁI THẬT (đừng giả định khác đi)
- Đã xong 08/12/2026: Supabase project famcare (Singapore), 6 bảng
  families/family_members/lab_results/lab_indicators/medications/reminders,
  RLS bật cả 6, bucket lab-results Private + 4 policy chỉ authenticated.
- Chưa xong: chạy Flutter/Auth/test insert-select trên laptop Windows
  (đang hoãn). Flutter starter đã có nhưng chưa chạy thử.
- Migration v2 là BẢN NHÁP chưa chạy, còn 3 lỗ hổng RLS đã biết (xóa mềm
  không thu hồi quyền; member tự tạo owner được; owner tự nâng plan
  premium được). Không tự chạy migration lên Supabase.
- Tin tuyển phỏng vấn đã soạn, chưa gửi. Quà 100.000đ/beta 2 tuần là giả
  định chưa xác nhận.

LUẬT BẮT BUỘC
1. Không push thẳng main, không tự merge, không tự deploy. Làm trên nhánh
   riêng theo ticket, trả diff/PR để tôi duyệt.
2. Không commit secret: .env, Supabase key thật, service role key, Gemini
   API key. Khóa Gemini chỉ ở Edge Function secrets; .env Flutter chỉ chứa
   SUPABASE_URL + SUPABASE_ANON_KEY ở local và phải bị git ignore.
3. Code mới từ đầu; tuyệt đối không dùng code/dữ liệu HeySheep/Pathomics.
4. AI chỉ trả JSON, người dùng xác nhận rồi mới lưu chính thức
   (pending -> processing -> ready -> verified, lỗi thì failed).
   AI không chẩn đoán, không kê đơn, không khuyên đổi thuốc.
5. RLS là ranh giới bảo mật thật. Không nới policy để "cho chạy trước".
6. Không bịa kết quả test/key/số liệu. Chưa chạy được thì ghi rõ
   "chưa kiểm chứng" và lý do.
7. Chỉ làm đúng ticket được giao. Việc ngoài phạm vi thì ghi lại, không
   tự làm tiện tay.
8. Kẹt vì thiếu quyết định/quyền: dừng, nêu câu hỏi + 2-3 phương án,
   chờ tôi chọn.

TICKET ĐƯỢC GIAO
Mã ticket: [FAM-XX]
[ Dán nguyên văn ticket FAM-XX từ mục 4 của kế hoạch vào đây,
  gồm mục tiêu, đầu vào, đầu ra, các bước, tiêu chí nghiệm thu,
  kiểm chứng, phụ thuộc. ]
File đầu vào đính kèm: [liệt kê file đã đính kèm / đường dẫn trong repo]
Nhánh cần tạo: [feat/fam-xx-...]

KẾT QUẢ PHẢI TRẢ LẠI
- Danh sách file đã đổi + tóm tắt thay đổi 3-5 dòng
- Lệnh kiểm chứng đã chạy + output nguyên văn phần quan trọng
- Ảnh chụp nếu ticket có UI hoặc kiểm thử tay
- Phần chưa kiểm chứng và lý do
- Rủi ro/điểm cần tôi chú ý khi duyệt
- Xác nhận đã grep diff, không có .env/key thật

Bắt đầu bằng việc nhắc lại bạn hiểu ticket thế nào và kế hoạch làm trong
5 dòng, rồi mới code. Nếu ticket mâu thuẫn với luật ở trên, dừng và hỏi tôi.
```

---

## 7. Rủi ro và điểm chặn

| Rủi ro / điểm chặn | Mức | Cách giảm thiểu trong kế hoạch này |
|---|---|---|
| Migration v2 chạy khi chưa vá 3 lỗ hổng RLS → dữ liệu sức khỏe lộ cho người đã bị xóa khỏi gia đình, member tự nâng quyền, bypass premium | Cao | FAM-02 quyết định + gộp vá trước FAM-03; FAM-15 rà soát lại trước beta; không mời gia đình thật khi chưa đạt FAM-15 |
| Buổi 3–4 Flutter/Auth hoãn lâu → tuần 2 code xong nhưng không test được trong app, lỗi dồn cuối | Cao | FAM-01 là điều kiện tiên quyết ghi rõ ở FAM-06/07/08; việc không cần Flutter (FAM-02, FAM-04, FAM-16/17) làm song song để không đứng yên |
| AI trích xuất sai số/đơn vị → mất niềm tin, sai KPI >90% | Cao | JSON schema + kiểm tra bổ sung, màn hình xác nhận bắt buộc, đo độ chính xác ở FAM-08, `confidence < 0.8` đánh dấu nổi bật, không tự lưu |
| `explanation_vi` trượt thành chẩn đoán/kê đơn | Cao | Prompt cấm rõ, disclaimer bắt buộc, FAM-08 kiểm tra nội dung, FAM-14 duyệt văn bản trước beta |
| Secret lọt vào repo public (Gemini key, service role, `.env`) | Cao | Luật mục 2.4, grep diff ở mọi lần bàn giao/review, khóa Gemini chỉ ở Edge Function secrets; lọt thì thu hồi key trước tiên |
| Supabase free pause sau 1 tuần không hoạt động (500 MB DB, 1 GB Storage) | Trung bình | FAM-21 mở Dashboard/app 1–2 lần/tuần; chỉ lên Pro $25/tháng khi có beta thật và nguyxn duyệt chi |
| Viewer vẫn upload/xóa file ở tầng Storage (policy mới chặn "đã đăng nhập") | Trung bình | Quy ước đường dẫn `<family_id>/...` từ FAM-06; FAM-15 siết policy theo `family_id` + vai trò trước beta |
| Tuyển không đủ 10 gia đình hoặc lệch cơ cấu → kết luận phỏng vấn lệch | Trung bình | FAM-16 chấm sàng lọc 6/8, cơ cấu 3/3/2/2, chạy song song từ sớm thay vì chờ app xong |
| Hứa quà/beta khi giả định chưa xác nhận | Trung bình | B2 chặn FAM-16; tin nhắn ghi rõ giả định, nguyxn chốt trước khi gửi |
| GitLab Ultimate trial hết đầu 01/2027 trước khi kịp dùng | Thấp | FAM-20 là tùy chọn, có hạn cứng; không xây quy trình phụ thuộc Ultimate, GitHub vẫn là chính |
| Agent báo "xong" khi chưa kiểm chứng (đặc biệt Flutter không chạy được ở workspace Mu Sẻ) | Trung bình | Mẫu bàn giao mục 5.3 bắt buộc output + phần chưa kiểm chứng; Agent A review mục 5.4; ticket UI chỉ đóng khi có bằng chứng chạy thật |
| Phạm vi phình (thanh toán, chat bác sĩ, đặt lịch) làm vỡ lộ trình 6 tuần | Trung bình | Phạm vi cứng 7 P0 ở luật mục 2.10; việc ngoài phạm vi vào backlog, nguyxn quyết định ở FAM-19/FAM-22 |

---

## Phụ lục — File tham chiếu nhanh

| Nội dung | Đường dẫn |
|---|---|
| PRD v1.2 (PDF) | `files/prd-mvp-ho-so-suc-khoe-gia-dinh/prd-mvp-ho-so-suc-khoe-gia-dinh.pdf` |
| PRD outline | `files/prd-mvp-ho-so-suc-khoe-gia-dinh/.src/OUTLINE.md` |
| Checklist tuần 1 | `files/week1-supabase/week1-checklist.md` |
| Schema tuần 1 | `files/week1-supabase/supabase-schema.sql` |
| Flutter starter | `files/week1-supabase/flutter-starter/` |
| Checklist tuần 2 | `files/week2-prep/week2-checklist.md` |
| Migration v2 (nháp) | `files/week2-prep/supabase-migration-v2.sql` |
| Rà soát bảo mật migration v2 | `files/week2-prep/migration-v2-security-review.md` |
| Prompt + JSON schema Gemini | `files/week2-prep/gemini-extraction-prompt.md` |
| Tin nhắn tuyển (nháp) | `files/recruitment/recruitment-messages.md` |
| Kịch bản phỏng vấn | `files/famcare-interview-script-10-families/` |
| Kế hoạch này | `files/agent-plan/famcare-agent-build-plan.md` |

*Tài liệu lập ngày 13/12/2026 dựa trên trạng thái thật ghi ở mục 1. Cập nhật
sau mỗi ticket xong theo FAM-22; không sửa trạng thái thành "đã xong" khi
chưa có bằng chứng kiểm chứng.*
