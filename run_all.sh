#!/usr/bin/env bash
#
# Chạy (flutter run) cả 4 app cùng lúc — hot reload đồng loạt bằng một phím.
#
#   ./run_all.sh [repo...] [cờ...]
#     repo : me-truyen-chu | me-truyen-tranh | me-phim | me-podcast
#            (không ghi = chạy hết cả 4)
#
#   Cờ:
#     --macos            Chạy trên macOS desktop — MẶC ĐỊNH, khỏi ghi
#     --chrome           Chạy trên Chrome
#     --iphone           Chạy trên iPhone đang cắm (tự dò máy)
#     -d, --device <id>  Chọn máy cụ thể (UDID / tên / id flutter)
#     --release|--profile Đổi build mode (mặc định debug — chỉ debug mới hot reload)
#     --clean            `flutter clean` trước khi chạy (chậm hơn nhiều). Dùng khi
#                        build hỏng vô cớ — hay gặp nhất là repo bị copy từ chỗ khác
#                        sang, build/ còn đường dẫn tuyệt đối cũ -> Xcode chửi
#                        "Stale file ... outside of the allowed root paths".
#     --logs <dir>       Thư mục log (mặc định: thư mục tạm, in ra lúc chạy)
#     -h, --help         In hướng dẫn
#
#   Mặc định chạy thẳng trên macOS desktop này: mở 4 cửa sổ cạnh nhau,
#   sửa code -> bấm r là cả bộ reload. Ghi đè bằng biến môi trường: DEVICE
#
#   Phím tắt khi đang chạy (cần terminal thật):
#     r  hot reload TẤT CẢ      s  xem app nào còn sống
#     R  hot restart TẤT CẢ     q  thoát (tắt sạch)
#
# Mỗi app một process group riêng -> Ctrl+C tắt cả cây tiến trình con, không để
# lại dart/xcodebuild mồ côi. Hot reload gửi SIGUSR1 tới pid trong --pid-file
# (cơ chế chính chủ của flutter) nên 4 app không phải giành stdin.
#
# Muốn BUILD + CÀI bản release lên iPhone thì dùng ./build_all_to_iphone.sh.
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALL_REPOS=(me-truyen-chu me-truyen-tranh me-phim me-podcast)

# In khối chú thích đầu file, từ dòng 3 tới dòng không-phải-comment đầu tiên.
usage() { awk 'NR>=3 && /^#/ { sub(/^# ?/, ""); print; next } NR>=3 { exit }' "${BASH_SOURCE[0]}"; }

# --- Đọc tham số ---
REPOS=()
DEVICE="${DEVICE:-}"
DEVICE_KIND="macos"
[[ -n "$DEVICE" ]] && DEVICE_KIND="explicit"
MODE="debug"
DO_CLEAN=0
LOGDIR=""
while (( $# )); do
  case "$1" in
    -d|--device) [[ -n "${2:-}" ]] || { echo "❌ $1 thiếu giá trị" >&2; exit 1; }
                 DEVICE="$2"; DEVICE_KIND="explicit"; shift ;;
    --logs)      [[ -n "${2:-}" ]] || { echo "❌ $1 thiếu giá trị" >&2; exit 1; }
                 LOGDIR="$2"; shift ;;
    --iphone)    DEVICE_KIND="iphone" ;;
    --macos)     DEVICE_KIND="macos" ;;
    --chrome)    DEVICE_KIND="chrome" ;;
    --release)   MODE="release" ;;
    --profile)   MODE="profile" ;;
    --debug)     MODE="debug" ;;
    --clean)     DO_CLEAN=1 ;;
    -h|--help)   usage; exit 0 ;;
    -*)          echo "❌ Cờ không hiểu: $1" >&2; usage >&2; exit 1 ;;
    *)  [[ -f "$ROOT/$1/pubspec.yaml" ]] || { echo "❌ Không thấy app Flutter: $1" >&2; exit 1; }
        REPOS+=("$1") ;;
  esac
  shift
done
(( ${#REPOS[@]} )) || REPOS=("${ALL_REPOS[@]}")

command -v flutter >/dev/null 2>&1 || { echo "❌ Không thấy 'flutter' trong PATH." >&2; exit 1; }

# --- Dò máy: dùng chung helper của repo, không tự chế luật riêng ---
source_detect_iphone() {
  local r
  for r in "${REPOS[@]}" "${ALL_REPOS[@]}"; do
    [[ -f "$ROOT/$r/scripts/lib/detect_iphone.sh" ]] || continue
    # shellcheck source=/dev/null
    source "$ROOT/$r/scripts/lib/detect_iphone.sh"
    return 0
  done
  return 1
}

case "$DEVICE_KIND" in
  explicit) ;;
  macos)    DEVICE="macos" ;;
  chrome)   DEVICE="chrome" ;;
  iphone)
    DEVICE="$(source_detect_iphone && detect_iphone 2>/dev/null || true)"
    [[ -n "$DEVICE" ]] || {
      echo "❌ Không tìm thấy iPhone. Cắm máy (đã mở khoá + tin tưởng) rồi thử lại," >&2
      echo "   hoặc truyền UDID: $0 -d <udid>" >&2; exit 1; }
    ;;
esac

IS_MOBILE=1
[[ "$DEVICE" == "macos" || "$DEVICE" == "chrome" ]] && IS_MOBILE=0

echo "📱 Máy: $DEVICE   ⚙️  Mode: $MODE"
echo "📦 Chạy ${#REPOS[@]} app: ${REPOS[*]}"
[[ "$MODE" == "debug" ]] || echo "⚠️  Mode $MODE KHÔNG có hot reload — phím r/R sẽ vô tác dụng."
if (( IS_MOBILE )) && (( ${#REPOS[@]} > 1 )); then
  echo "⚠️  iOS chỉ cho 1 app chạy foreground — mấy app kia bị treo nền, hot reload có thể không ăn."
  echo "    Muốn thấy cả ${#REPOS[@]} app cùng lúc: $0 --macos"
  (( ${#REPOS[@]} > 3 )) && echo "    (tài khoản dev miễn phí cũng chỉ cài được 3 app trên một máy)"
fi
echo

# --- Khởi động ---
LOGDIR="${LOGDIR:-$(mktemp -d)}"
mkdir -p "$LOGDIR" || exit 1
PIDDIR="$(mktemp -d)"

set -m  # job control: mỗi app một process group -> kill được cả cây con

PIDS=(); NAMES=(); STATE=()
start_app() {
  local repo="$1"
  (
    cd "$ROOT/$repo" || exit 1
    (( DO_CLEAN )) && flutter clean >/dev/null 2>&1
    exec flutter run -d "$DEVICE" "--$MODE" --pid-file "$PIDDIR/$repo.pid"
  ) >"$LOGDIR/$repo.log" 2>&1 </dev/null &
  PIDS+=("$!"); NAMES+=("$repo"); STATE+=("pending")
  printf '   ▶ %-18s log: %s\n' "$repo" "$LOGDIR/$repo.log"
}

(( DO_CLEAN )) && echo "🧹 Có --clean: build lại từ đầu, lâu hơn hẳn."
echo "🚀 Khởi động (build lần đầu mất ~1–2 phút/app)…"
for repo in "${REPOS[@]}"; do start_app "$repo"; done
echo

# --- Chờ từng app sẵn sàng (pid-file xuất hiện = signal handler đã gắn) ---
wait_ready() {
  local deadline=$(( $(date +%s) + 600 )) pending i repo
  while :; do
    pending=0
    for (( i = 0; i < ${#NAMES[@]}; i++ )); do
      [[ "${STATE[$i]}" == "pending" ]] || continue
      repo="${NAMES[$i]}"
      if [[ -f "$PIDDIR/$repo.pid" ]]; then
        STATE[$i]="ready"; echo "   ✅ $repo sẵn sàng"
      elif ! kill -0 "${PIDS[$i]}" 2>/dev/null; then
        STATE[$i]="dead"
        echo "   ❌ $repo thoát sớm — 8 dòng cuối log:"
        tail -8 "$LOGDIR/$repo.log" | sed 's/^/      /'
        grep -q 'allowed root paths' "$LOGDIR/$repo.log" \
          && echo "      → build/ còn đường dẫn cũ. Chạy: $0 $repo --clean"
      else
        pending=$(( pending + 1 ))
      fi
    done
    (( pending )) || return 0
    if (( $(date +%s) >= deadline )); then
      echo "   ⏳ Quá 10 phút mà còn $pending app chưa xong — cứ để chạy tiếp, xem log ở trên."
      return 0
    fi
    sleep 1
  done
}
wait_ready
echo

# --- Điều khiển ---
signal_all() {
  local sig="$1" label="$2" n=0 repo pid
  for repo in "${NAMES[@]}"; do
    pid="$(cat "$PIDDIR/$repo.pid" 2>/dev/null || true)"
    [[ -n "$pid" ]] && kill -"$sig" "$pid" 2>/dev/null && n=$(( n + 1 ))
  done
  echo "$label → $n/${#NAMES[@]} app"
}

status_all() {
  local i
  for (( i = 0; i < ${#NAMES[@]}; i++ )); do
    if kill -0 "${PIDS[$i]}" 2>/dev/null; then
      printf '  %-18s 🟢 đang chạy\n' "${NAMES[$i]}"
    else
      printf '  %-18s ⚫️ đã tắt (log: %s)\n' "${NAMES[$i]}" "$LOGDIR/${NAMES[$i]}.log"
    fi
  done
}

alive_count() {
  local i n=0
  for (( i = 0; i < ${#PIDS[@]}; i++ )); do
    kill -0 "${PIDS[$i]}" 2>/dev/null && n=$(( n + 1 ))
  done
  echo "$n"
}

STOPPING=0
stop_all() {
  (( STOPPING )) && return 0
  STOPPING=1
  trap '' INT TERM
  echo
  echo "🛑 Đang tắt…"
  local i
  for (( i = 0; i < ${#PIDS[@]}; i++ )); do
    kill -TERM -"${PIDS[$i]}" 2>/dev/null || kill -TERM "${PIDS[$i]}" 2>/dev/null
  done
  wait 2>/dev/null
  rm -rf "$PIDDIR"
  echo "📁 Log: $LOGDIR"
}
trap 'stop_all; exit 130' INT TERM

if [[ -t 0 ]]; then
  echo "⌨️  r = hot reload tất cả · R = hot restart · s = trạng thái · q = thoát"
  while (( $(alive_count) > 0 )); do
    read -r -s -n 1 -t 1 key || continue
    case "$key" in
      r) signal_all USR1 "🔥 Hot reload" ;;
      R) signal_all USR2 "♻️  Hot restart" ;;
      s) status_all ;;
      q) break ;;
    esac
  done
else
  echo "ℹ️  Không có terminal tương tác → bỏ phím tắt, chạy tới khi app thoát."
  wait
fi

stop_all

# --- Tổng kết ---
echo
echo "═══════════════════ TỔNG KẾT ═══════════════════"
FAILED=0
for (( i = 0; i < ${#NAMES[@]}; i++ )); do
  if [[ "${STATE[$i]}" == "dead" ]]; then
    printf '  %-18s ❌ hỏng lúc khởi động\n' "${NAMES[$i]}"; FAILED=1
  else
    printf '  %-18s ✅ đã chạy\n' "${NAMES[$i]}"
  fi
done
(( FAILED )) && exit 1
exit 0
