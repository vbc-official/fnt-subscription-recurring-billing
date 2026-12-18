#!/usr/bin/env node
"use strict";

const fs = require("fs");
const path = require("path");

const SKILL_SPEC = {
  "id": "419",
  "slug": "fnt-subscription-recurring-billing",
  "title": "Thiết kế hệ thống thu phí định kỳ (SaaS Subscription), gia hạn và nhắc nợ",
  "description": "Thiết kế hệ thống quản lý gói cước định kỳ (SaaS Subscription Billing) phù hợp thị trường Việt Nam: chu kỳ tháng/năm, nâng/hạ gói (Proration), gia hạn tự động qua Tokenization/VietQR nhắc nợ, Grace Period và Dunning Workflow.",
  "category": "Tích hợp Web/App & Fintech Việt Nam",
  "language": "vi",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Danh mục gói cước (Plans & Pricing)",
      "detail": "Mã gói, chu kỳ (MONTHLY, YEARLY), giá VND, giới hạn tính năng (quotas) và số ngày dùng thử (trial_days)."
    },
    {
      "field": "Phương thức thu tiền hỗ trợ",
      "detail": "Chuyển khoản VietQR định kỳ (Manual Invoice + QR) và/hoặc Thẻ quốc tế / Ví điện tử có lưu Token (Recurring Token)."
    },
    {
      "field": "Chính sách Grace Period & Dunning",
      "detail": "Số ngày ân hạn sau khi đến hạn chưa thanh toán (ví dụ 3-7 ngày) và lịch nhắc nợ (-7d, -3d, 0d, +3d)."
    },
    {
      "field": "Quy tắc nâng/hạ gói",
      "detail": "Nâng gói áp dụng ngay (tính bù trừ tiền), hạ gói áp dụng vào đầu chu kỳ tiếp theo."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Thiết kế Schema Plans, Subscriptions và Invoices",
      "actions": [
        "Tách biệt `plans` (cấu hình gói), `subscriptions` (trạng thái thuê bao của tenant, current_period_start, current_period_end, cancel_at_period_end) và `subscription_invoices` (hóa đơn từng kỳ).",
        "Lưu snapshot giá và quyền lợi gói tại thời điểm đăng ký để việc tăng giá gói trong tương lai không làm nhảy giá khách hàng cũ (trừ khi có thông báo di chuyển)."
      ]
    },
    {
      "stepTitle": "Xây dựng Job sinh Hóa đơn gia hạn và VietQR nhắc nợ",
      "actions": [
        "Trước ngày hết hạn chu kỳ 5-7 ngày, tự động sinh `subscription_invoices` trạng thái OPEN kèm mã VietQR động mới cho kỳ tiếp theo.",
        "Nếu khách có lưu Token thẻ/ví, thực hiện trừ tiền tự động vào ngày đến hạn; nếu trừ thất bại hoặc dùng VietQR, chuyển sang luồng Dunning nhắc thanh toán."
      ]
    },
    {
      "stepTitle": "Triển khai Dunning Workflow & Grace Period",
      "actions": [
        "Gửi thông báo nhắc gia hạn theo lịch (T-7 ngày, T-1 ngày, ngày hết hạn T0, và T+3 ngày trong thời gian ân hạn) qua Email và Zalo ZNS kèm link thanh toán 1 chạm.",
        "Trong thời gian `PAST_DUE` (Grace Period), vẫn cho phép dùng dịch vụ kèm banner nhắc nhở; hết Grace Period mới chuyển sang `SUSPENDED` (chặn ghi, chỉ cho đọc/gia hạn)."
      ]
    },
    {
      "stepTitle": "Tính toán Nâng gói (Upgrade) và Hạ gói (Downgrade)",
      "actions": [
        "Khi khách Upgrade giữa kỳ: tính số tiền còn dư của gói cũ = `old_price * (remaining_seconds / total_period_seconds)`, số tiền cần trả thêm = `new_price - unused_credit`.",
        "Khi khách Downgrade: đánh dấu `scheduled_plan_id`, giữ nguyên gói hiện tại đến hết `current_period_end` rồi mới chuyển sang gói mới ở kỳ sau."
      ]
    },
    {
      "stepTitle": "Đồng bộ Quyền lợi (Entitlements) và Gia hạn chống trùng",
      "actions": [
        "Cập nhật cache quyền lợi/quota của tenant ngay khi invoice chuyển sang PAID.",
        "Đảm bảo mỗi chu kỳ của một subscription chỉ sinh tối đa 1 invoice (UNIQUE constraint trên `(subscription_id, period_start)`)."
      ]
    }
  ],
  "rules": [
    "Tiền hoàn quy đổi khi nâng gói giữa kỳ: `unused_credit = Math.floor(old_plan_price * (period_end - now) / (period_end - period_start))`.",
    "Số tiền thanh toán nâng gói: `amount_due = Math.max(0, new_plan_price - unused_credit)` (đặt lại chu kỳ mới từ thời điểm nâng gói).",
    "Chống sinh hóa đơn trùng: `UNIQUE(subscription_id, billing_cycle_key)` trên bảng `subscription_invoices`."
  ],
  "pitfalls": [
    "Khóa cứng tài khoản ngay phút đầu tiên hết hạn mà không có Grace Period, khiến khách hàng đang dùng dịch vụ bị gián đoạn đột ngột chỉ vì quên chuyển khoản cuối tuần.",
    "Cron job sinh hóa đơn chạy lỗi và chạy lại làm tạo ra 2 hóa đơn cho cùng 1 tháng, gửi 2 tin nhắn đòi tiền cho khách.",
    "Cho phép hạ gói ngay lập tức rồi hoàn tiền mặt lắt nhắt gây phức tạp kế toán và hóa đơn điện tử."
  ],
  "checklist": [
    "Database schema cho `plans`, `subscriptions`, `subscription_invoices` với unique cycle constraint.",
    "SubscriptionService hỗ trợ subscribe, upgrade (có proration), downgrade (cuối kỳ) và cancel.",
    "Billing Cron Job sinh hóa đơn định kỳ và thực thi lịch nhắc nợ Dunning (Email/ZNS).",
    "Middleware kiểm tra trạng thái Subscription (ACTIVE / PAST_DUE / SUSPENDED) trên API ứng dụng."
  ]
};

function buildTemplate() {
  const tpl = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    tpl[item.field] = "";
  }
  return tpl;
}

function validateInput(payload) {
  const present = [];
  const missing = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const val = payload[item.field];
    if (val === undefined || val === null || String(val).trim() === "") missing.push(item.field);
    else present.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const score = total > 0 ? Math.round((present.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missing.length === 0, readinessPercent: score, presentFields: present, missingFields: missing };
}

function main() {
  const args = process.argv.slice(2);
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const target = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(target, JSON.stringify(buildTemplate(), null, 2) + "\n", "utf8");
    console.log("Created template:", target);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const result = validateInput(JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")));
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  if (args.includes("--checklist")) {
    SKILL_SPEC.checklist.forEach((item, i) => console.log(`${i + 1}. [ ] ${item}`));
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    requiredFields: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (require.main === module) {
  main();
}

module.exports = { SKILL_SPEC, buildTemplate, validateInput };
