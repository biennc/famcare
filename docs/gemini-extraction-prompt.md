# FamCare — Prompt + JSON schema trích xuất chỉ số xét nghiệm bằng Gemini

> Dùng trong Edge Function `parse-lab` (Tuần 2). App Flutter không gọi Gemini
> trực tiếp và không chứa khóa API; khóa chỉ nằm trong Edge Function secrets.
>
> Quy tắc bất biến: **AI chỉ trả JSON theo schema dưới đây, người dùng xác
> nhận ở màn hình xác nhận rồi mới lưu chính thức**
> (`lab_results.status`: `pending → processing → ready → verified`, lỗi thì
> `failed`). **AI không chẩn đoán**, không kê đơn, không khuyên đổi thuốc.

## 1. Prompt gửi Gemini (bản nháp để test với phiếu mẫu)

```text
Bạn là bộ trích xuất dữ liệu xét nghiệm cho ứng dụng FamCare. Nhiệm vụ duy
nhất của bạn là đọc phiếu kết quả xét nghiệm trong file đính kèm (PDF hoặc
ảnh, tiếng Việt) và trả về đúng MỘT đối tượng JSON theo schema ở cuối.
Không viết thêm bất kỳ chữ nào ngoài JSON: không giải thích, không markdown,
không bọc trong ```.

Quy tắc trích xuất:
1. Chỉ trích xuất thông tin NHÌN THẤY trên phiếu. Không suy đoán, không bổ
   sung chỉ số không có trên phiếu, không tự sửa số liệu cho "hợp lý".
2. lab_date: ngày xét nghiệm/lấy mẫu ghi trên phiếu, định dạng YYYY-MM-DD.
   Không thấy ngày thì để null. Không dùng ngày hôm nay thay thế.
3. Mỗi chỉ số trên phiếu là một phần tử trong indicators, giữ nguyên thứ tự
   trên phiếu:
   - indicator_name: tên chỉ số như trên phiếu, viết lại cho dễ đọc nếu cần
     (ví dụ "Đường huyết lúc đói", "HbA1c", "Cholesterol toàn phần").
   - value_numeric: giá trị số, dùng dấu chấm thập phân (7.2). Nếu kết quả
     là chữ (ví dụ "Âm tính", "Dương tính", "Không thấy") thì để null.
   - value_text: giá trị dạng chữ như trên phiếu; nếu đã có value_numeric
     thì để null.
   - unit: đơn vị như trên phiếu (mg/dL, mmol/L, %, U/L...). Không có đơn vị
     thì để null. KHÔNG tự quy đổi đơn vị.
   - reference_range: khoảng tham chiếu như trên phiếu (ví dụ "3.9 - 6.4"),
     kèm đơn vị nếu phiếu ghi kèm. Không có thì để null.
   - is_abnormal: true chỉ khi phiếu đánh dấu bất thường (H/L, *, in đậm,
     mũi tên) HOẶC giá trị nằm ngoài reference_range ghi trên phiếu. Không
     chắc thì để false.
   - explanation_vi: 1-2 câu tiếng Việt dễ hiểu cho người lớn tuổi, giải
     thích chỉ số này đo cái gì và khoảng tham chiếu nghĩa là gì. Chỉ giải
     thích khái niệm. TUYỆT ĐỐI không chẩn đoán bệnh, không kết luận người
     bệnh mắc bệnh gì, không khuyên dùng/đổi/ngừng thuốc, không khuyên đi
     khám gấp hay không. Nếu chỉ số bất thường, chỉ được nói nên trao đổi
     với bác sĩ điều trị khi tái khám.
   - confidence: độ tin cậy bạn đọc đúng dòng này, từ 0 đến 1. Chữ mờ, bị
     che, hoặc bạn phải đoán thì cho dưới 0.8.
4. ai_summary: 2-3 câu tiếng Việt tóm tắt phiếu này gồm nhóm chỉ số nào,
   có bao nhiêu chỉ số được đánh dấu bất thường. Không chẩn đoán, không
   kết luận tình trạng sức khỏe.
5. Nếu file không phải phiếu xét nghiệm, hoặc mờ tới mức không đọc được chỉ
   số nào, trả về JSON với indicators là mảng rỗng, lab_date null, và
   ai_summary nói rõ không đọc được. Không bịa chỉ số.
6. Không đưa tên bệnh nhân, số điện thoại, địa chỉ, mã bệnh nhân hay bất kỳ
   thông tin định danh nào vào JSON, kể cả khi nhìn thấy trên phiếu.

Schema JSON bắt buộc:
{
  "lab_date": "YYYY-MM-DD hoặc null",
  "ai_summary": "string",
  "indicators": [
    {
      "indicator_name": "string",
      "value_numeric": number hoặc null,
      "value_text": "string hoặc null",
      "unit": "string hoặc null",
      "reference_range": "string hoặc null",
      "is_abnormal": true/false,
      "explanation_vi": "string",
      "confidence": number từ 0 đến 1
    }
  ]
}
```

## 2. JSON schema (để Edge Function kiểm tra trước khi lưu nháp)

Edge Function phải kiểm tra JSON Gemini trả về theo schema này; không đạt thì
không lưu nháp, chuyển `lab_results.status = 'failed'` hoặc gắn cờ chờ nhập
tay — không tự sửa số liệu.

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "title": "FamCareLabExtraction",
  "type": "object",
  "additionalProperties": false,
  "required": ["lab_date", "ai_summary", "indicators"],
  "properties": {
    "lab_date": {
      "type": ["string", "null"],
      "pattern": "^\\d{4}-\\d{2}-\\d{2}$"
    },
    "ai_summary": { "type": "string", "maxLength": 1000 },
    "indicators": {
      "type": "array",
      "maxItems": 200,
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "indicator_name",
          "value_numeric",
          "value_text",
          "unit",
          "reference_range",
          "is_abnormal",
          "explanation_vi",
          "confidence"
        ],
        "properties": {
          "indicator_name": { "type": "string", "minLength": 1, "maxLength": 200 },
          "value_numeric": { "type": ["number", "null"] },
          "value_text": { "type": ["string", "null"], "maxLength": 200 },
          "unit": { "type": ["string", "null"], "maxLength": 50 },
          "reference_range": { "type": ["string", "null"], "maxLength": 100 },
          "is_abnormal": { "type": "boolean" },
          "explanation_vi": { "type": "string", "maxLength": 1000 },
          "confidence": { "type": "number", "minimum": 0, "maximum": 1 }
        },
        "anyOf": [
          { "properties": { "value_numeric": { "type": "number" } }, "required": ["value_numeric"] },
          { "properties": { "value_text": { "type": "string", "minLength": 1 } }, "required": ["value_text"] }
        ]
      }
    }
  }
}
```

Kiểm tra bổ sung ngoài JSON schema (làm trong Edge Function):

- `lab_date` phải là ngày thật và không ở tương lai quá 1 ngày; sai thì để
  người dùng sửa ở màn hình xác nhận, không tự đoán ngày khác.
- Mỗi chỉ số phải có đúng một trong hai: `value_numeric` hoặc `value_text`.
- `confidence < 0.8`: vẫn lưu nháp nhưng màn hình xác nhận phải đánh dấu nổi
  bật để người dùng kiểm tra kỹ dòng đó.
- `indicators` rỗng: coi như trích xuất thất bại, chuyển `failed`, gợi ý
  chụp lại rõ hơn hoặc nhập tay.

## 3. Ánh xạ JSON → bảng Supabase

| Trường JSON | Cột đích | Ghi chú |
|---|---|---|
| `lab_date` | `lab_results.lab_date` | Người dùng sửa được ở màn hình xác nhận |
| `ai_summary` | `lab_results.ai_summary` | Tóm tắt nháp, hiển thị kèm disclaimer |
| `indicators[].indicator_name` | `lab_indicators.indicator_name` | Giữ nhất quán tên để vẽ biểu đồ xu hướng sau này |
| `indicators[].value_numeric` | `lab_indicators.value_numeric` | Null nếu kết quả là chữ |
| `indicators[].value_text` | `lab_indicators.value_text` | Null nếu đã có giá trị số |
| `indicators[].unit` | `lab_indicators.unit` | Không tự quy đổi đơn vị |
| `indicators[].reference_range` | `lab_indicators.reference_range` | Như trên phiếu |
| `indicators[].is_abnormal` | `lab_indicators.is_abnormal` | Theo dấu hiệu trên phiếu / khoảng tham chiếu |
| `indicators[].explanation_vi` | `lab_indicators.explanation_vi` | Chỉ giải thích khái niệm, không chẩn đoán |
| `indicators[].confidence` | (chưa có cột) | Schema Tuần 1 chưa có cột confidence; Tuần 2 chỉ dùng để đánh dấu ở màn hình xác nhận, cân nhắc thêm cột khi rà soát migration sau |

`family_id`, `lab_result_id`, `member_id` của mỗi dòng `lab_indicators` lấy
từ bản ghi `lab_results` đang xử lý, **không** lấy từ JSON của AI.

## 4. Ví dụ JSON hợp lệ (dữ liệu mẫu tự tạo, không phải người thật)

```json
{
  "lab_date": "2026-12-01",
  "ai_summary": "Phiếu gồm nhóm chỉ số đường huyết và mỡ máu. Có 1 chỉ số được đánh dấu bất thường. Nội dung chỉ để tham khảo, không thay chẩn đoán của bác sĩ.",
  "indicators": [
    {
      "indicator_name": "Đường huyết lúc đói",
      "value_numeric": 7.2,
      "value_text": null,
      "unit": "mmol/L",
      "reference_range": "3.9 - 6.4 mmol/L",
      "is_abnormal": true,
      "explanation_vi": "Chỉ số này đo lượng đường trong máu khi chưa ăn sáng. Khoảng tham chiếu là mức thường thấy ở người khỏe mạnh; cao hơn khoảng này là lý do nên trao đổi với bác sĩ điều trị khi tái khám.",
      "confidence": 0.97
    },
    {
      "indicator_name": "HbA1c",
      "value_numeric": 6.1,
      "value_text": null,
      "unit": "%",
      "reference_range": "4.0 - 5.6 %",
      "is_abnormal": true,
      "explanation_vi": "HbA1c phản ánh mức đường huyết trung bình trong khoảng 2-3 tháng gần đây, không chỉ tại thời điểm lấy máu.",
      "confidence": 0.95
    },
    {
      "indicator_name": "HbsAg",
      "value_numeric": null,
      "value_text": "Âm tính",
      "unit": null,
      "reference_range": "Âm tính",
      "is_abnormal": false,
      "explanation_vi": "Đây là xét nghiệm sàng lọc virus viêm gan B. Kết quả ghi trên phiếu là âm tính.",
      "confidence": 0.99
    }
  ]
}
```

## 5. Việc cần kiểm chứng khi test với phiếu mẫu

- [ ] Ít nhất 3–5 phiếu mẫu đã ẩn danh, gồm phiếu rõ, phiếu chụp nghiêng,
      phiếu mờ và 1 file không phải phiếu xét nghiệm.
- [ ] Độ chính xác trích xuất ≥ 90% chỉ số so với phiếu gốc (mốc KPI PRD),
      tính riêng lỗi sai số, sai đơn vị, thiếu chỉ số, thừa chỉ số.
- [ ] Không có `explanation_vi` nào chứa chẩn đoán, tên bệnh kết luận cho
      người bệnh, hay lời khuyên thuốc men.
- [ ] JSON luôn parse được và đạt schema ở mục 2; trường hợp hỏng thì vào
      `failed`, không lưu nháp nửa vời.
- [ ] Không có thông tin định danh (tên, SĐT, mã bệnh nhân) lọt vào JSON,
      log của Edge Function, hay `ai_summary`.
