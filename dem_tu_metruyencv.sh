#!/usr/bin/env bash
#
# Đếm tủ truyện "Đang đọc" trên metruyencv — xem máy chủ thật sự có bao nhiêu
# bộ, và API chia trang có đúng không (so với số app đồng bộ về được).
#
#   ./dem_tu_metruyencv.sh [--limit N]
#     --limit N   Số mục mỗi trang (bội số của 5, mặc định 15 — y như app)
#     -h|--help   In hướng dẫn
#
# Đăng nhập: có file .metruyencv_login (cạnh script, đã .gitignore) hoặc biến
# môi trường METRUYENCV_EMAIL / METRUYENCV_PASSWORD thì đăng nhập mới mỗi lần
# chạy. Không có thì dùng phiên me-truyen-chu đã lưu trên máy (phải đăng nhập
# metruyencv trong app trước). Chỉ in con số, không in token/mật khẩu.
#
set -uo pipefail

usage() { awk 'NR>=3 && /^#/ { sub(/^# ?/, ""); print; next } NR>=3 { exit }' "${BASH_SOURCE[0]}"; }

LIMIT=15
while (( $# )); do
  case "$1" in
    --limit) [[ "${2:-}" =~ ^[0-9]+$ ]] || { echo "❌ --limit cần một số" >&2; exit 1; }
             LIMIT="$2"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "❌ Cờ không hiểu: $1" >&2; usage >&2; exit 1 ;;
  esac
  shift
done

for cmd in curl jq plutil; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "❌ Thiếu '$cmd'." >&2; exit 1; }
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
API="https://backend.metruyencv.com/api"
MAX_PAGES=200

# shellcheck source=/dev/null
[[ -f "$ROOT/.metruyencv_login" ]] && source "$ROOT/.metruyencv_login"

# --- Phiên đã lưu (id nguồn metruyencv trong app là "lono") ---
# Bản app mới (ai.autonomous.*) trước, bản cũ sau.
PLISTS=(
  "$HOME/Library/Containers/ai.autonomous.metruyenchu/Data/Library/Preferences/ai.autonomous.metruyenchu.plist"
  "$HOME/Library/Preferences/ai.autonomous.metruyenchu.plist"
  "$HOME/Library/Containers/com.metruyen.metruyenMoi/Data/Library/Preferences/com.metruyen.metruyenMoi.plist"
  "$HOME/Library/Preferences/com.metruyen.metruyenMoi.plist"
)
TOKEN=""; USER_ID=""

# Đăng nhập bằng email/mật khẩu -> TOKEN mới. Body dựng bằng jq để mật khẩu có
# ký tự đặc biệt không làm vỡ JSON.
login_with_password() {
  local body res status
  body="$(jq -n --arg e "$METRUYENCV_EMAIL" --arg p "$METRUYENCV_PASSWORD" \
    '{email: $e, password: $p, device_name: "MeTruyenChu-Flutter"}')"
  res="$(curl -sS -w $'\n%{http_code}' -X POST "$API/auth/login" \
    -H 'content-type: application/json' -H 'accept: application/json' \
    -H 'x-app: MeTruyenChu' -A 'Mozilla/5.0' --data @- <<<"$body")" || return 1
  status="${res##*$'\n'}"
  if [[ "$status" != "200" ]]; then
    echo "❌ Đăng nhập thất bại (HTTP $status): $(jq -r '.message // empty' <<<"${res%$'\n'*}" 2>/dev/null)" >&2
    return 1
  fi
  TOKEN="$(jq -r '.data.token // empty' <<<"${res%$'\n'*}")"
  [[ -n "$TOKEN" ]]
}

if [[ -n "${METRUYENCV_EMAIL:-}" && -n "${METRUYENCV_PASSWORD:-}" ]]; then
  login_with_password || exit 1
  echo "🔑 Đã đăng nhập: $METRUYENCV_EMAIL"
fi

for p in "${PLISTS[@]}"; do
  [[ -n "$TOKEN" ]] && break
  [[ -f "$p" ]] || continue
  t="$(plutil -extract flutter.auth_token_lono raw -o - "$p" 2>/dev/null || true)"
  u="$(plutil -extract flutter.auth_user_id_lono raw -o - "$p" 2>/dev/null || true)"
  if [[ -n "$t" && -n "$u" ]]; then
    TOKEN="$t"; USER_ID="$u"
    echo "🔑 Phiên lấy từ: $(basename "$p")"
    break
  fi
done
[[ -n "$TOKEN" ]] || {
  echo "❌ Không thấy phiên metruyencv. Mở app me-truyen-chu, đăng nhập metruyencv rồi chạy lại." >&2
  exit 1; }

# GET $1 (path + query) -> body vào $BODY, mã HTTP vào $STATUS.
BODY=""; STATUS=""
api_get() {
  local out
  out="$(curl -sS -w $'\n%{http_code}' \
    -H "authorization: Bearer $TOKEN" -H 'x-app: MeTruyenChu' \
    -H 'accept: application/json' -A 'Mozilla/5.0' "$API/$1")" || { STATUS="000"; BODY=""; return; }
  STATUS="${out##*$'\n'}"
  BODY="${out%$'\n'*}"
}

api_get "account"
if [[ "$STATUS" == "401" ]]; then
  echo "❌ Phiên đã HẾT HẠN (401). Đăng nhập lại metruyencv trong app rồi chạy lại." >&2
  exit 1
fi
echo "👤 /account -> HTTP $STATUS"
# Đăng nhập bằng mật khẩu thì chưa có user_id — lấy từ tài khoản.
[[ -n "$USER_ID" ]] || USER_ID="$(jq -r '(.data.user.id // .data.id // empty) | tostring' <<<"$BODY")"
[[ -n "$USER_ID" ]] || { echo "❌ Không đọc được user_id từ /account." >&2; exit 1; }

ALL_IDS="$(mktemp)"; trap 'rm -f "$ALL_IDS" "$ALL_IDS".*' EXIT

for gender in 1 2; do
  echo
  echo "== gender=$gender"
  : > "$ALL_IDS.g"
  stale=0
  for (( page = 1; page <= MAX_PAGES; page++ )); do
    api_get "readings?filter%5Bgender%5D=$gender&limit=$LIMIT&page=$page&user_id=$USER_ID"
    if [[ "$STATUS" != "200" ]]; then
      echo "  trang $page: HTTP $STATUS -> dừng"
      break
    fi
    (( page == 1 )) && echo "  khoá ngoài data: $(jq -c 'del(.data)' <<<"$BODY" | cut -c1-300)"

    jq -r '.data[]?.book_id | tostring' <<<"$BODY" > "$ALL_IDS.p"
    n="$(wc -l < "$ALL_IDS.p" | tr -d ' ')"
    new="$(sort -u "$ALL_IDS.p" | comm -23 - <(sort -u "$ALL_IDS.g") | wc -l | tr -d ' ')"
    cat "$ALL_IDS.p" >> "$ALL_IDS.g"

    (( page <= 3 || new == 0 || page % 10 == 0 )) && echo "  trang $page: $n mục, $new mới"
    (( n == 0 )) && break
    if (( new == 0 )); then
      stale=$(( stale + 1 ))
      (( stale >= 2 )) && { echo "  -> 2 trang liền không có truyện mới: API đang lặp lại, dừng"; break; }
    else
      stale=0
    fi
    sleep 0.3
  done
  echo "  gender=$gender: $(sort -u "$ALL_IDS.g" | wc -l | tr -d ' ') bộ"
  cat "$ALL_IDS.g" >> "$ALL_IDS"
done

echo
echo "📚 TỔNG (không trùng): $(sort -u "$ALL_IDS" | grep -c .) bộ"
