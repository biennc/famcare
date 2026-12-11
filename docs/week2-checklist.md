# FamCare — Chuẩn bị Tuần 2: Upload PDF + Gemini trích xuất + Màn hình xác nhận

> Mục tiêu cuối Tuần 2: người dùng đã đăng nhập chọn được 1 file PDF/ảnh kết quả
> xét nghiệm cho 1 thành viên, file lên bucket `lab-results` (Private), Edge
> Function `parse-lab` gọi Gemini trích xuất chỉ số thành JSON, người dùng xem
> lại, sửa nếu cần, rồi xác nhận thì mới lưu chính thức vào `lab_indicators`.
>
> Trạng thái hiện tại (đầu vào của tuần này): Supabase project `famcare`
> (Singapore) đã có 6 bảng + RLS + bucket `lab-results` Private (xong 08/12/2026).
> PRD hiện hành: v1.2 (Supabase).
>
> ⚠️ **Điều kiện tiên quyết chưa xong:** Buổi 3–4 Tuần 1 (chạy Flutter, nối
> Supabase bằng `.env` local, bật Auth Email, đăng nhập test, test
> insert/select + RLS chặn đọc chéo) đang **tạm hoãn theo quyết định của chủ
> dự án**. Checklist này viết để chuẩn bị trước; các bước kiểm thử trong app
> chỉ thực hiện được sau khi Buổi 3–4 xong. Không bỏ qua bước đó để nhảy
> thẳng vào upload — upload mà chưa kiểm chứng Auth/RLS thì lỗi sẽ rất khó
> phân biệt là lỗi app, lỗi policy hay lỗi Edge Function.

## Nguyên tắc không đổi trong cả tuần

1. **AI chỉ trả JSON, không tự lưu.** Chỉ số chỉ thành dữ liệu chính thức
   (`lab_results.status = 'verified'`) sau khi người dùng xác nhận ở màn hình
   xác nhận. Trước đó là bản nháp (`ready`).
2. **AI không chẩn đoán.** `explanation_vi` chỉ giải thích chỉ số là gì, khoảng
   tham chiếu nghĩa là gì, kèm disclaimer "chỉ tham khảo, không thay chẩn đoán
   của bác sĩ". Không kết luận bệnh, không kê đơn, không khuyên đổi thuốc.
3. **Khóa Gemini chỉ nằm ở server.** Chỉ lưu trong **Edge Function secrets**
   (`supabase secrets set GEMINI_API_KEY=...` hoặc Dashboard > Edge Functions >
   Secrets). Tuyệt đối không đưa khóa Gemini vào app Flutter, không đưa vào
   `.env` của Flutter (file đó chỉ chứa `SUPABASE_URL` và `SUPABASE_ANON_KEY`),
   không commit lên GitHub.
4. **File gốc không công khai.** Bucket `lab-results` giữ Private; app đọc file
   qua signed URL ngắn hạn. Đường dẫn file theo mẫu
   `<family_id>/<member_id>/<lab_result_id>.<đuôi>` để sau này siết Storage
   policy theo `family_id` (hiện tại policy mới chặn ở mức "đã đăng nhập").
5. **Không dùng dữ liệu thật của người khác để test.** Chỉ dùng PDF của chính
   mình đã ẩn danh, hoặc phiếu mẫu tự tạo, cho tới khi có consent của gia đình
   beta.

## Buổi 1 — Rà soát migration v2 + chuẩn bị khóa Gemini (khoảng 45–60 phút, không cần chạy Flutter)

1. Đọc `supabase-migration-v2.sql` trong thư mục này (bản DRAFT): thêm trạng
   thái `failed`, cột `role` (owner/member/viewer) + RLS cho viewer chỉ đọc,
   cột `deleted_at` (xóa mềm) và cột `plan` (free/premium) trên `families`.
2. Sao lưu trước khi chạy bất cứ thứ gì: Dashboard > Database > Backups kiểm
   tra bản sao lưu gần nhất; gói miễn phí thì xuất thủ công các bảng hiện có
   (Table Editor > Export) và lưu local.
3. Chỉ khi đã đọc và đồng ý mới chạy migration trong SQL Editor, rồi kiểm tra:
   - `lab_results` nhận được `status = 'failed'`;
   - `family_members` có cột `role`, người tạo gia đình là `owner`;
   - cả 6 bảng có `deleted_at`, `families` có `plan = 'free'`;
   - RLS vẫn bật trên cả 6 bảng.
4. Tạo Gemini API key trong Google AI Studio bằng tài khoản cá nhân, lưu vào
   trình quản lý mật khẩu. Chưa dán key vào bất kỳ file code nào ở bước này.
5. Đọc `gemini-extraction-prompt.md` và chuẩn bị 3–5 phiếu mẫu đã ẩn danh để
   test trích xuất (gồm ít nhất 1 phiếu có chỉ số ngoài khoảng tham chiếu và
   1 phiếu chụp mờ/nghiêng để test trường hợp `failed`).

**Thành công khi:** migration v2 đã chạy (hoặc đã có quyết định rõ ràng là để
sau, kèm lý do), có Gemini API key lưu an toàn, có bộ phiếu mẫu test. Chưa cần
app chạy được ở buổi này.

## Buổi 2 — Edge Function `parse-lab` (khoảng 60–90 phút, vẫn chưa cần app)

1. Tạo Edge Function tên `parse-lab` (Deno/TypeScript) trong Supabase
   Dashboard > Edge Functions, hoặc bằng Supabase CLI nếu đã cài:
   `supabase functions new parse-lab`.
2. Đặt secret: `supabase secrets set GEMINI_API_KEY=<key>` (hoặc Dashboard >
   Edge Functions > Secrets). Kiểm tra lại: key không xuất hiện trong code,
   không xuất hiện trong repo.
3. Viết logic `parse-lab` theo đúng luồng trạng thái:
   - Nhận `lab_result_id` từ app (kèm JWT của người dùng); kiểm tra người gọi
     thuộc gia đình của bản ghi đó (dùng RLS/`is_family_member`, không tin
     `family_id` client tự gửi lên).
   - Đổi `lab_results.status`: `pending` → `processing`.
   - Tải file từ bucket `lab-results` bằng service role (chỉ trong Edge
     Function), gửi kèm prompt + JSON schema trong
     `gemini-extraction-prompt.md` tới Gemini.
   - Kiểm tra JSON trả về theo schema: thiếu trường bắt buộc, giá trị không
     phải số ở trường số, đơn vị lạ → không tự đoán, chuyển `failed` hoặc
     gắn cờ để người dùng nhập tay.
   - Hợp lệ → lưu bản nháp chỉ số, ghi `ai_summary`, đổi trạng thái `ready`.
     **Chưa** chuyển `verified` — bước đó chỉ xảy ra khi người dùng xác nhận.
   - Gemini lỗi/timeout/JSON hỏng → đổi trạng thái `failed`, ghi lý do lỗi
     ngắn gọn (không ghi nội dung phiếu vào log).
4. Test Edge Function bằng cách gọi trực tiếp (Dashboard > Edge Functions >
   Invoke, hoặc curl với JWT test) trên 1 bản ghi `lab_results` tạo tay trong
   Table Editor trỏ tới 1 file mẫu đã upload tay lên bucket.

**Thành công khi:** gọi `parse-lab` với phiếu mẫu cho ra `status = 'ready'` và
các dòng `lab_indicators` nháp khớp phiếu; gọi với file hỏng/mờ cho ra
`status = 'failed'` chứ không treo ở `processing`; khóa Gemini không lộ ở
client hay repo.

## Buổi 3 — Màn hình upload trong Flutter (khoảng 60–90 phút, cần Buổi 3–4 Tuần 1 đã xong)

> Buổi này chỉ bắt đầu khi app đã chạy được, đăng nhập email thành công và
> test insert/select + RLS đọc chéo đã đạt. Nếu chưa, làm Buổi 3–4 Tuần 1
> trước rồi quay lại đây.

1. Thêm chọn file (PDF/JPG/PNG, tối đa 20 MB theo PRD) và chọn thành viên
   trước khi upload; mỗi tài liệu gắn đúng 1 thành viên.
2. Upload file lên bucket `lab-results` theo đường dẫn
   `<family_id>/<member_id>/<lab_result_id>.<đuôi>`; tạo dòng `lab_results`
   với `status = 'pending'`, `file_path`, `file_name`, `uploaded_by`.
3. Gọi Edge Function `parse-lab` với `lab_result_id`; màn hình hiển thị trạng
   thái đang xử lý (`processing`) và không chặn người dùng ở lại chờ.
4. Danh sách tài liệu theo thành viên hiển thị trạng thái từng phiếu:
   đang xử lý / chờ xác nhận / đã lưu / lỗi (kèm nút thử lại hoặc nhập tay
   khi `failed`).

**Thành công khi:** từ app thật, upload 1 phiếu mẫu lên được bucket, thấy dòng
`lab_results` tương ứng trong Dashboard, và trạng thái chuyển
`pending → processing → ready` (hoặc `failed` với file hỏng) mà không cần can
thiệp tay vào Dashboard.

## Buổi 4 — Màn hình xác nhận + kiểm thử đầu-cuối (khoảng 60–90 phút)

1. Màn hình xác nhận hiển thị từng chỉ số AI trích xuất: tên, giá trị, đơn vị,
   khoảng tham chiếu, cờ bất thường, `explanation_vi`, và độ tin cậy thấp thì
   đánh dấu nổi bật để người dùng kiểm tra kỹ.
2. Người dùng sửa được mọi trường, xóa được chỉ số thừa, thêm được chỉ số
   thiếu; ngày xét nghiệm (`lab_date`) sửa được trước khi lưu.
3. Bấm xác nhận → cập nhật `lab_indicators` theo bản đã sửa và chuyển
   `lab_results.status` sang `verified`. Bấm hủy → giữ nguyên `ready` (bản
   nháp), không mất dữ liệu.
4. Kiểm thử đầu-cuối tối thiểu:
   - Phiếu rõ nét: trích xuất đúng ≥ 90% chỉ số so với phiếu gốc (mốc KPI PRD).
   - Phiếu mờ/hỏng: vào `failed`, app gợi ý nhập tay, không crash.
   - Tài khoản gia đình khác: không xem được file, không xem được chỉ số,
     không gọi được `parse-lab` cho bản ghi của gia đình kia.
   - Viewer (nếu đã chạy migration v2): xem được nhưng không upload/sửa/xóa
     được.
   - Mất mạng giữa chừng khi upload: báo lỗi rõ ràng, không tạo bản ghi rác
     ở trạng thái `processing` vĩnh viễn.
5. Dọn dữ liệu test, ghi lại kết quả kiểm thử và các trường hợp AI trích sai
   để cải tiến prompt ở tuần sau.

**Thành công khi:** trọn luồng upload → trích xuất → xác nhận → `verified`
chạy được trên app thật với phiếu mẫu, và các trường hợp lỗi ở trên đều có
hành vi rõ ràng thay vì treo hoặc lưu sai lặng lẽ.

## Ngoài phạm vi Tuần 2 (để tuần sau, tránh phình việc)

- Biểu đồ xu hướng theo `indicator_name` + thời gian (Tuần 3–4 theo PRD).
- Nhắc thuốc/tái khám bằng thông báo cục bộ (Tuần 5).
- Siết Storage policy theo `family_id` trong đường dẫn file (làm cùng lúc với
  vai trò viewer, sau khi migration v2 đã ổn định).
- Thanh toán gói premium 49.000đ/tháng — cột `plan` chỉ chuẩn bị sẵn dữ liệu.

## Checklist tổng kết Tuần 2

- [ ] Đã rà soát và quyết định chạy/không chạy migration v2 (sau sao lưu)
- [ ] Gemini API key chỉ nằm trong Edge Function secrets
- [ ] Edge Function `parse-lab` chạy được với phiếu mẫu, lỗi thì `failed`
- [ ] (Tiên quyết) Buổi 3–4 Tuần 1: Flutter chạy, Auth + insert/select đạt
- [ ] Upload PDF/ảnh từ app lên bucket `lab-results` Private thành công
- [ ] Màn hình xác nhận sửa/xóa/thêm chỉ số được, xác nhận mới `verified`
- [ ] Kiểm thử đầu-cuối đạt các trường hợp ở Buổi 4, đã dọn dữ liệu test
