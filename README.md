# Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ

> **Nhóm chuyên môn:** Tích hợp Web/App & Fintech Việt Nam | **Kho độc lập:** `vbc-official/fnt-subscription-recurring-billing` | **Giấy phép:** MIT

Thiết kế hệ thống quản lý gói cước định kỳ (SaaS Subscription Billing) phù hợp thị trường Việt Nam: chu kỳ tháng/năm, nâng/hạ gói (Proration), gia hạn tự động qua Tokenization/VietQR nhắc nợ, Grace Period và Dunning Workflow.

---

## 1. Chức năng cốt lõi của Skill

Skill này giúp AI Agent và người dùng thực hiện trọn vẹn nghiệp vụ **Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ** theo quy trình chuẩn hóa:
1. **Kiểm tra & thu thập đủ đầu vào bắt buộc:** Tự động rà soát 4 trường dữ liệu đầu vào trước khi xử lý.
2. **Thực thi theo quy trình 5 bước chuẩn:** Dẫn dắt từng bước từ phân tích điều kiện, áp dụng căn cứ pháp lý đến hoàn thiện hồ sơ/kết quả đầu ra.
3. **Kiểm soát rủi ro & nghiệm thu:** Áp dụng các quy tắc kiểm soát bắt buộc, cảnh báo lỗi thường gặp và xuất checklist nghiệm thu 4 điểm.

## 2. Khi nào kích hoạt & Câu lệnh gọi mẫu

- Xây dựng phần mềm SaaS, nền tảng học trực tuyến hoặc dịch vụ thành viên thu phí theo tháng/quý/năm tại Việt Nam.
- Cần thiết kế luồng thu phí phù hợp với thói quen thanh toán chuyển khoản VietQR (không có auto-debit) kết hợp thẻ quốc tế/ví điện tử.
- Cần xử lý chuẩn xác nghiệp vụ nâng gói giữa kỳ (Upgrade Proration), hết hạn gói (Grace Period) và gửi thông báo nhắc gia hạn.

**Ví dụ câu lệnh gọi AI Agent (Prompt mẫu):**
- *"Áp dụng skill `fnt-subscription-recurring-billing` để thực hiện: Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ."*
- *"Kiểm tra dữ liệu đầu vào và lập checklist nghiệm thu cho nghiệp vụ Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ."*
- *"Hướng dẫn chi tiết từng bước và cảnh báo lỗi thường gặp khi làm Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ."*

## 3. Căn cứ pháp lý & Chuẩn nghiệp vụ

- Kiến trúc Subscription Lifecycle: TRIALING -> ACTIVE -> PAST_DUE (Grace Period) -> SUSPENDED/CANCELED.
- Công thức tính bù trừ nâng cấp gói giữa kỳ (Proration): giá trị còn lại của gói cũ trừ vào giá gói mới theo số ngày/giờ chưa sử dụng.
- Nghiệp vụ Dunning (nhắc nợ nhiều bước qua Email + Zalo ZNS) phù hợp với đặc thù khách hàng Việt Nam hay thanh toán thủ công qua VietQR.

## 4. Dữ liệu đầu vào cần chuẩn bị

| Trường dữ liệu | Mô tả & Yêu cầu cụ thể |
| :--- | :--- |
| **Danh mục gói cước (Plans & Pricing)** | Mã gói, chu kỳ (MONTHLY, YEARLY), giá VND, giới hạn tính năng (quotas) và số ngày dùng thử (trial_days). |
| **Phương thức thu tiền hỗ trợ** | Chuyển khoản VietQR định kỳ (Manual Invoice + QR) và/hoặc Thẻ quốc tế / Ví điện tử có lưu Token (Recurring Token). |
| **Chính sách Grace Period & Dunning** | Số ngày ân hạn sau khi đến hạn chưa thanh toán (ví dụ 3-7 ngày) và lịch nhắc nợ (-7d, -3d, 0d, +3d). |
| **Quy tắc nâng/hạ gói** | Nâng gói áp dụng ngay (tính bù trừ tiền), hạ gói áp dụng vào đầu chu kỳ tiếp theo. |

**Mẫu JSON đầu vào (`input.json`):**
```json
{
  "Danh mục gói cước (Plans & Pricing)": "<Mã gói, chu kỳ (MONTHLY, YEARLY), giá VND, giới >",
  "Phương thức thu tiền hỗ trợ": "<Chuyển khoản VietQR định kỳ (Manual Invoice + QR>",
  "Chính sách Grace Period & Dunning": "<Số ngày ân hạn sau khi đến hạn chưa thanh toán (>",
  "Quy tắc nâng/hạ gói": "<Nâng gói áp dụng ngay (tính bù trừ tiền), hạ gói>"
}
```

## 5. Quy trình thực hiện chi tiết từng bước

### Bước 1: Thiết kế Schema Plans, Subscriptions và Invoices
  - Tách biệt `plans` (cấu hình gói), `subscriptions` (trạng thái thuê bao của tenant, current_period_start, current_period_end, cancel_at_period_end) và `subscription_invoices` (hóa đơn từng kỳ).
  - Lưu snapshot giá và quyền lợi gói tại thời điểm đăng ký để việc tăng giá gói trong tương lai không làm nhảy giá khách hàng cũ (trừ khi có thông báo di chuyển).

### Bước 2: Xây dựng Job sinh Hóa đơn gia hạn và VietQR nhắc nợ
  - Trước ngày hết hạn chu kỳ 5-7 ngày, tự động sinh `subscription_invoices` trạng thái OPEN kèm mã VietQR động mới cho kỳ tiếp theo.
  - Nếu khách có lưu Token thẻ/ví, thực hiện trừ tiền tự động vào ngày đến hạn; nếu trừ thất bại hoặc dùng VietQR, chuyển sang luồng Dunning nhắc thanh toán.

### Bước 3: Triển khai Dunning Workflow & Grace Period
  - Gửi thông báo nhắc gia hạn theo lịch (T-7 ngày, T-1 ngày, ngày hết hạn T0, và T+3 ngày trong thời gian ân hạn) qua Email và Zalo ZNS kèm link thanh toán 1 chạm.
  - Trong thời gian `PAST_DUE` (Grace Period), vẫn cho phép dùng dịch vụ kèm banner nhắc nhở; hết Grace Period mới chuyển sang `SUSPENDED` (chặn ghi, chỉ cho đọc/gia hạn).

### Bước 4: Tính toán Nâng gói (Upgrade) và Hạ gói (Downgrade)
  - Khi khách Upgrade giữa kỳ: tính số tiền còn dư của gói cũ = `old_price * (remaining_seconds / total_period_seconds)`, số tiền cần trả thêm = `new_price - unused_credit`.
  - Khi khách Downgrade: đánh dấu `scheduled_plan_id`, giữ nguyên gói hiện tại đến hết `current_period_end` rồi mới chuyển sang gói mới ở kỳ sau.

### Bước 5: Đồng bộ Quyền lợi (Entitlements) và Gia hạn chống trùng
  - Cập nhật cache quyền lợi/quota của tenant ngay khi invoice chuyển sang PAID.
  - Đảm bảo mỗi chu kỳ của một subscription chỉ sinh tối đa 1 invoice (UNIQUE constraint trên `(subscription_id, period_start)`).

## 6. Công thức, Định mức & Quy tắc kiểm soát

- Tiền hoàn quy đổi khi nâng gói giữa kỳ: `unused_credit = Math.floor(old_plan_price * (period_end - now) / (period_end - period_start))`.
- Số tiền thanh toán nâng gói: `amount_due = Math.max(0, new_plan_price - unused_credit)` (đặt lại chu kỳ mới từ thời điểm nâng gói).
- Chống sinh hóa đơn trùng: `UNIQUE(subscription_id, billing_cycle_key)` trên bảng `subscription_invoices`.

## 7. Lỗi thường gặp & Checklist nghiệm thu

### Lỗi thực tế cần tránh
- [!] Khóa cứng tài khoản ngay phút đầu tiên hết hạn mà không có Grace Period, khiến khách hàng đang dùng dịch vụ bị gián đoạn đột ngột chỉ vì quên chuyển khoản cuối tuần.
- [!] Cron job sinh hóa đơn chạy lỗi và chạy lại làm tạo ra 2 hóa đơn cho cùng 1 tháng, gửi 2 tin nhắn đòi tiền cho khách.
- [!] Cho phép hạ gói ngay lập tức rồi hoàn tiền mặt lắt nhắt gây phức tạp kế toán và hóa đơn điện tử.

### Checklist đầu ra bắt buộc
- [ ] Database schema cho `plans`, `subscriptions`, `subscription_invoices` với unique cycle constraint.
- [ ] SubscriptionService hỗ trợ subscribe, upgrade (có proration), downgrade (cuối kỳ) và cancel.
- [ ] Billing Cron Job sinh hóa đơn định kỳ và thực thi lịch nhắc nợ Dunning (Email/ZNS).
- [ ] Middleware kiểm tra trạng thái Subscription (ACTIVE / PAST_DUE / SUSPENDED) trên API ứng dụng.

## 8. Hướng dẫn Cài đặt & Cấu trúc Kho

### Cài đặt trực tiếp vào dự án / công cụ AI
```bash
git clone https://github.com/vbc-official/fnt-subscription-recurring-billing.git
```

- **Antigravity Plugin:** chép thư mục này vào `%USERPROFILE%\.gemini\config\plugins\fnt-subscription-recurring-billing` (Windows) hoặc `~/.gemini/config/plugins/fnt-subscription-recurring-billing` (macOS/Linux).
- **Standalone Skill (Antigravity / Claude Code / Codex / Cursor / Gemini CLI):** chép `skills/fnt-subscription-recurring-billing/` vào `.agents/skills/fnt-subscription-recurring-billing` hoặc `.claude/skills/fnt-subscription-recurring-billing`.

### Cấu trúc tệp trong Repository
```text
fnt-subscription-recurring-billing/
├── SKILL.md                              # Hướng dẫn chuẩn cho AI Agent (YAML + 6 mục)
├── skills/fnt-subscription-recurring-billing/SKILL.md         # Bản tương thích Plugin/Agents
├── plugin.json                           # Metadata Antigravity Plugin
├── README.md                             # Tài liệu hướng dẫn đầy đủ
└── assets/icon.svg
```

## Giấy phép

MIT License - Copyright (c) 2026 Vietnam Enterprise Community Development Co., Ltd. (VBC).
