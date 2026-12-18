#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="419"
SKILL_SLUG="fnt-subscription-recurring-billing"
REPO_URL="https://github.com/vbc-official/fnt-subscription-recurring-billing.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Danh mục gói cước (Plans & Pricing)" "Mã gói, chu kỳ (MONTHLY, YEARLY), giá VND, giới hạn tính năng (quotas) và số ngày dùng thử (trial_days)."
  printf '  - %s: %s\n' "Phương thức thu tiền hỗ trợ" "Chuyển khoản VietQR định kỳ (Manual Invoice + QR) và/hoặc Thẻ quốc tế / Ví điện tử có lưu Token (Recurring Token)."
  printf '  - %s: %s\n' "Chính sách Grace Period & Dunning" "Số ngày ân hạn sau khi đến hạn chưa thanh toán (ví dụ 3-7 ngày) và lịch nhắc nợ (-7d, -3d, 0d, +3d)."
  printf '  - %s: %s\n' "Quy tắc nâng/hạ gói" "Nâng gói áp dụng ngay (tính bù trừ tiền), hạ gói áp dụng vào đầu chu kỳ tiếp theo."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Database schema cho `plans`, `subscriptions`, `subscription_invoices` với unique cycle constraint."
  printf '%s\n' "2. [ ] SubscriptionService hỗ trợ subscribe, upgrade (có proration), downgrade (cuối kỳ) và cancel."
  printf '%s\n' "3. [ ] Billing Cron Job sinh hóa đơn định kỳ và thực thi lịch nhắc nợ Dunning (Email/ZNS)."
  printf '%s\n' "4. [ ] Middleware kiểm tra trạng thái Subscription (ACTIVE / PAST_DUE / SUSPENDED) trên API ứng dụng."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --playbook)
    printf 'Workflow Playbook for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. Thiết kế Schema Plans, Subscriptions và Invoices"
  printf '   - %s\n' "Tách biệt `plans` (cấu hình gói), `subscriptions` (trạng thái thuê bao của tenant, current_period_start, current_period_end, cancel_at_period_end) và `subscription_invoices` (hóa đơn từng kỳ)."
  printf '   - %s\n' "Lưu snapshot giá và quyền lợi gói tại thời điểm đăng ký để việc tăng giá gói trong tương lai không làm nhảy giá khách hàng cũ (trừ khi có thông báo di chuyển)."
  printf '%s\n' "2. Xây dựng Job sinh Hóa đơn gia hạn và VietQR nhắc nợ"
  printf '   - %s\n' "Trước ngày hết hạn chu kỳ 5-7 ngày, tự động sinh `subscription_invoices` trạng thái OPEN kèm mã VietQR động mới cho kỳ tiếp theo."
  printf '   - %s\n' "Nếu khách có lưu Token thẻ/ví, thực hiện trừ tiền tự động vào ngày đến hạn; nếu trừ thất bại hoặc dùng VietQR, chuyển sang luồng Dunning nhắc thanh toán."
  printf '%s\n' "3. Triển khai Dunning Workflow & Grace Period"
  printf '   - %s\n' "Gửi thông báo nhắc gia hạn theo lịch (T-7 ngày, T-1 ngày, ngày hết hạn T0, và T+3 ngày trong thời gian ân hạn) qua Email và Zalo ZNS kèm link thanh toán 1 chạm."
  printf '   - %s\n' "Trong thời gian `PAST_DUE` (Grace Period), vẫn cho phép dùng dịch vụ kèm banner nhắc nhở; hết Grace Period mới chuyển sang `SUSPENDED` (chặn ghi, chỉ cho đọc/gia hạn)."
  printf '%s\n' "4. Tính toán Nâng gói (Upgrade) và Hạ gói (Downgrade)"
  printf '   - %s\n' "Khi khách Upgrade giữa kỳ: tính số tiền còn dư của gói cũ = `old_price * (remaining_seconds / total_period_seconds)`, số tiền cần trả thêm = `new_price - unused_credit`."
  printf '   - %s\n' "Khi khách Downgrade: đánh dấu `scheduled_plan_id`, giữ nguyên gói hiện tại đến hết `current_period_end` rồi mới chuyển sang gói mới ở kỳ sau."
  printf '%s\n' "5. Đồng bộ Quyền lợi (Entitlements) và Gia hạn chống trùng"
  printf '   - %s\n' "Cập nhật cache quyền lợi/quota của tenant ngay khi invoice chuyển sang PAID."
  printf '   - %s\n' "Đảm bảo mỗi chu kỳ của một subscription chỉ sinh tối đa 1 invoice (UNIQUE constraint trên `(subscription_id, period_start)`)."
    printf '\nRules & Guardrails:\n'
  printf '  * %s\n' "Tiền hoàn quy đổi khi nâng gói giữa kỳ: `unused_credit = Math.floor(old_plan_price * (period_end - now) / (period_end - period_start))`."
  printf '  * %s\n' "Số tiền thanh toán nâng gói: `amount_due = Math.max(0, new_plan_price - unused_credit)` (đặt lại chu kỳ mới từ thời điểm nâng gói)."
  printf '  * %s\n' "Chống sinh hóa đơn trùng: `UNIQUE(subscription_id, billing_cycle_key)` trên bảng `subscription_invoices`."
    ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
