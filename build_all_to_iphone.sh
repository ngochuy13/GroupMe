#!/usr/bin/env bash
#
# Gọi script build_to_iphone.sh của từng repo — build + cài cả bộ lên iPhone.
#
#   ./build_all_to_iphone.sh [repo...] [cờ...]
#     repo : me-truyen-chu | me-truyen-tranh | me-phim | me-podcast
#            (không ghi = làm hết cả 4)
#
#   Cờ:
#     --launch     Mở app sau khi cài (mặc định KHÔNG — 4 app tranh nhau bật thì vô nghĩa)
#     --clean      `flutter clean` trước khi build từng repo (chậm hơn nhiều)
#     --no-sync    Bỏ bước sync dữ liệu — chỉ repo nào có hỗ trợ mới nhận cờ này
#     -j|--parallel Build 4 app SONG SONG trước, rồi cài tuần tự (nhanh hơn)
#     -h|--help    In hướng dẫn
#
#   Ghi đè bằng biến môi trường: DEVICE (UDID/identifier của devicectl)
#
# Dò máy dùng ĐÚNG lib/detect_iphone.sh của các repo — cùng một chuẩn với
# scripts/build_to_iphone.sh, không thêm điều kiện riêng.
#
# Một repo hỏng KHÔNG chặn các repo còn lại; cuối cùng in bảng tổng kết và
# thoát khác 0 nếu có bất kỳ cái nào hỏng.
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALL_REPOS=(me-truyen-chu me-truyen-tranh me-phim me-podcast)

# In khối chú thích đầu file, từ dòng 3 tới dòng không-phải-comment đầu tiên.
# Không đếm số dòng: sửa header xong là help tự đúng, khỏi lệch như trước.
usage() { awk 'NR>=3 && /^#/ { sub(/^# ?/, ""); print; next } NR>=3 { exit }' "${BASH_SOURCE[0]}"; }

# --- Đọc tham số ---
REPOS=()
DO_LAUNCH=0
PARALLEL=0
PASS_FLAGS=()
for arg in "$@"; do
  case "$arg" in
    --launch)  DO_LAUNCH=1 ;;
    --clean)   PASS_FLAGS+=(--clean) ;;
    --no-sync) PASS_FLAGS+=(--no-sync) ;;
    -j|--parallel) PARALLEL=1 ;;
    -h|--help) usage; exit 0 ;;
    -*)        echo "❌ Cờ không hiểu: $arg" >&2; usage >&2; exit 1 ;;
    *)
      [[ -d "$ROOT/$arg" ]] || { echo "❌ Không thấy repo: $arg" >&2; exit 1; }
      REPOS+=("$arg")
      ;;
  esac
done
(( ${#REPOS[@]} )) || REPOS=("${ALL_REPOS[@]}")
(( DO_LAUNCH )) || PASS_FLAGS+=(--no-launch)

command -v flutter >/dev/null 2>&1 || { echo "❌ Không thấy 'flutter' trong PATH." >&2; exit 1; }
command -v xcrun   >/dev/null 2>&1 || { echo "❌ Không thấy 'xcrun' (cần Xcode)." >&2; exit 1; }

# --- Dò máy: dùng chung helper của repo, không tự chế luật riêng ---
# Từng thử siết "chỉ chạy khi tunnelState=connected" -> SAI: devicectl báo
# disconnected nhưng tunnel vẫn dựng được lúc cài. Bám theo repo cho chắc.
for r in "${REPOS[@]}" "${ALL_REPOS[@]}"; do
  if [[ -f "$ROOT/$r/scripts/lib/detect_iphone.sh" ]]; then
    # shellcheck source=/dev/null
    source "$ROOT/$r/scripts/lib/detect_iphone.sh"
    break
  fi
done

DEVICE="${DEVICE:-$(detect_iphone 2>/dev/null || true)}"
if [[ -z "$DEVICE" ]]; then
  echo "❌ Không tìm thấy iPhone. Cắm máy (đã mở khoá + tin tưởng) rồi thử lại," >&2
  echo "   hoặc truyền UDID: DEVICE=<udid> $0" >&2
  exit 1
fi
echo "📱 iPhone: $DEVICE"
echo "📦 Sẽ làm ${#REPOS[@]} repo: ${REPOS[*]}"
echo

# --- Chỉ chuyển tiếp cờ mà script con thực sự hiểu ---
# Mỗi repo có bộ cờ riêng (chỉ me-truyen-chu có --no-sync). Truyền cờ lạ là
# script con thoát ngay với "Cờ không hiểu".
# bash 3.2 (bản macOS ship sẵn) không có `mapfile` -> ghi vào mảng toàn cục.
FLAGS_FOR_SCRIPT=()
set_supported_flags() {
  local script="$1" f
  FLAGS_FOR_SCRIPT=()
  for f in ${PASS_FLAGS[@]+"${PASS_FLAGS[@]}"}; do
    grep -q -- "$f)" "$script" && FLAGS_FOR_SCRIPT+=("$f")
  done
}

# --- Pha 1: build song song (tuỳ chọn) ---
# Chỉ build, KHÔNG đụng iPhone — nên chạy song song vô hại. Bước cài phải tuần
# tự vì chỉ có một máy: đẩy nhiều gói cùng lúc là devicectl hỏng.
# Sau pha này, `flutter build` trong script con thành no-op tăng dần (rất nhanh),
# rồi nó cài — vẫn giữ script repo làm chuẩn, không chép lại logic cài.
if (( PARALLEL )) && (( ${#REPOS[@]} > 1 )); then
  echo "⚡ Pha 1: build ${#REPOS[@]} app song song…"
  LOGDIR="$(mktemp -d)"
  PIDS=(); PIDREPO=()
  for repo in "${REPOS[@]}"; do
    ( cd "$ROOT/$repo" && flutter build ios --release ) >"$LOGDIR/$repo.log" 2>&1 &
    PIDS+=($!); PIDREPO+=("$repo")
  done
  i=0
  for pid in "${PIDS[@]}"; do
    repo="${PIDREPO[$i]}"
    if wait "$pid"; then
      echo "   ✅ $repo build xong"
    else
      echo "   ❌ $repo BUILD HỎNG — log: $LOGDIR/$repo.log"
      tail -5 "$LOGDIR/$repo.log" | sed 's/^/      /'
    fi
    i=$((i+1))
  done
  echo "   (log đầy đủ: $LOGDIR)"
  echo
fi

# --- Pha 2: cài tuần tự qua script của từng repo ---
RESULTS=()
FAILED=0
for repo in "${REPOS[@]}"; do
  script="$ROOT/$repo/scripts/build_to_iphone.sh"
  echo "═══════════════════ $repo ═══════════════════"
  if [[ ! -x "$script" ]]; then
    echo "❌ Không thấy script chạy được: $script"
    RESULTS+=("$repo|THIẾU SCRIPT"); FAILED=1; echo; continue
  fi
  set_supported_flags "$script"
  start=$(date +%s)
  if DEVICE="$DEVICE" bash "$script" ${FLAGS_FOR_SCRIPT[@]+"${FLAGS_FOR_SCRIPT[@]}"}; then
    RESULTS+=("$repo|✅ xong ($(( $(date +%s) - start ))s)")
  else
    RESULTS+=("$repo|❌ HỎNG ($(( $(date +%s) - start ))s)"); FAILED=1
  fi
  echo
done

# --- Tổng kết ---
echo "═══════════════════ TỔNG KẾT ═══════════════════"
for r in "${RESULTS[@]}"; do printf '  %-18s %s\n' "${r%%|*}" "${r#*|}"; done
echo
if (( FAILED )); then
  echo "⚠️  Có repo hỏng — xem log phía trên. Build lỗi lạ thì thử: $0 --clean <repo>"
  exit 1
fi
echo "✅ Xong hết: đã build + cài ${#REPOS[@]} app lên iPhone."
(( DO_LAUNCH )) || echo "   (không tự mở app — bấm icon trên máy để chạy)"
