#!/usr/bin/env python3
"""Python runner and input validator for fnt-subscription-recurring-billing."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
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
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
