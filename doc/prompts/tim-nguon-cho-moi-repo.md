# Prompt — Tìm nguồn mới cho từng repo

> Chạy ở thư mục gốc workspace `GroupMe/`.
> - Tìm cho 1 repo: dòng đầu ghi `REPO=me-truyen-tranh`, rồi dán block dưới.
> - Chạy nền: `/loop 6h <dán block dưới>` — không ghi `REPO` thì mỗi lượt tự xoay sang repo lâu chưa được dò nhất. State nằm trong `registry.json` + `CHANGELOG.md` nên chạy lại không dò trùng.
> - Chỉ health-check: thêm `MODE=health`.

---

# Goal
Mỗi lượt **phải tìm thêm nguồn mới** cho repo đích. Repo đã đủ 10 nguồn **không phải** lý do để ngừng tìm.
1. **Tìm mới** (việc chính): mỗi lượt ra ≥ `TARGET` nguồn mới đã verify, khác kho với nguồn đang có.
2. **Giữ sàn**: mỗi repo luôn có ≥ 10 nguồn `healthy` khác kho. Tụt dưới sàn → lấp sàn trước.

Không tính nguồn chết, mirror, demo/giả.

# Tham số
- `MODE=discover` (mặc định) — tìm + verify + ghi registry. Health-check chỉ phần nhỏ. **Không đụng code app.**
- `MODE=health` — chỉ health-check, không tìm mới.
- `MODE=implement` — code nguồn đã verify vào app, làm đúng theo `doc/prompts/code-nguon-moi.md`.
- `REPO=<tên repo>` — repo đích. Bỏ trống → chọn repo có entry `discover` cũ nhất trong CHANGELOG (chưa repo nào có thì theo thứ tự `me-truyen-tranh`, `me-truyen-chu`, `me-phim`, `me-podcast`). **Mỗi lượt chỉ 1 repo** để budget dồn vào việc tìm.
- `TARGET=<n>` — số nguồn mới cần đạt mỗi lượt, mặc định `3`.

# State — đọc trước khi làm gì
- `<repo>/doc/sources/registry.json` — mảng nguồn, gồm cả ứng viên đã loại (`rejected`) để lượt sau khỏi probe lại.
- `<repo>/doc/sources/CHANGELOG.md` — append-only. Heading `## YYYY-MM-DD HH:mm — <mode>`. Entry `discover` phải ghi **hướng đã dò** để lượt sau xoay sang hướng khác.
- CHANGELOG repo nào chỉ ghi nguồn của repo đó. Cấm dán cùng một dòng tổng kết vào cả 4 repo.

Schema mỗi nguồn:
```json
{
  "id": "kebab-case-unique",
  "name": "Tên nguồn",
  "baseUrl": "https://<host thật đã probe>",
  "docsUrl": "https://... | null",
  "type": "api | scrape | rss | catalog",
  "auth": "none | api-key | oauth",
  "pricing": "free | freemium | paid",
  "coverage": { "vietnamese": true, "items": 0, "note": "" },
  "endpointsTested": ["GET /tim-kiem?q=...", "GET /truyen/<slug>", "GET /chuong/<id>"],
  "legalNote": "forbidden | no-tos | <tóm tắt ToS cho phép>",
  "status": "healthy | degraded | dead | untested | rejected",
  "mirrorOf": "id nguồn gốc | null",
  "foundVia": "hướng dò ra nguồn này",
  "lastCheckedAt": "YYYY-MM-DD",
  "latencyMs": 0,
  "inApp": false,
  "notes": "đáng dùng vì sao / lý do loại / quirk"
}
```

# Thế nào là "1 nguồn" hợp lệ — qua **hết** 5 cửa
1. **Gọi thật được**, tối thiểu: danh sách/tìm kiếm **và** chi tiết **và** nội dung (chương/tập/episode/stream). Thiếu nội dung thì không tính.
2. **Khác kho, không phải mirror.** Mirror = cùng chủ/cùng backend: domain redirect về nhau, hoặc cùng slug **và** cùng id chương, hoặc cùng giao diện + cùng API. **Trùng tên truyện không phải bằng chứng mirror** — truyện hot thì site nào cũng có. Cách thử: lấy 5 truyện ở trang **mới cập nhật** (đừng lấy trang hot/top) của ứng viên, so với 2 nguồn giống nó nhất đang có. Cùng slug + cùng chương mới nhất → mirror: `status: "rejected"`, ghi `mirrorOf`.
3. **Pháp lý tách khỏi kỹ thuật.** ToS cấm rõ việc crawl/dùng lại → `legalNote: "forbidden"`, `rejected`. Không tìm thấy ToS (đa số site truyện VN, kể cả toàn bộ nguồn app đang chạy) → `legalNote: "no-tos"` và **vẫn chấm kỹ thuật bình thường**. `status` chỉ phản ánh kỹ thuật.
4. **Bổ sung được thứ gì đó**, ít nhất một: có truyện/thể loại/nhóm dịch mà nguồn cũ không có; cập nhật nhanh hơn; ổn định hơn nguồn cùng loại đang flaky; có API JSON; dùng engine repo đã có parser (rẻ để implement). Ghi lý do vào `notes`.
5. **Không cần login/paywall** cho nội dung cơ bản. Chỉ cần User-Agent trình duyệt + Referer là được. Gặp trang JS challenge (Cloudflare "Just a moment…") thì app không vượt được → `rejected`.

# Budget mỗi lượt
- Lịch sự theo host: ≤ 6 request/host, cách nhau ≥ 1s. Tổng ≤ 60 request tới site nguồn. WebSearch và đọc GitHub không tính.
- Health-check trong `discover`: **tối đa 5 nguồn**, phần còn lại để tìm mới. Health-check không bao giờ được ăn hết budget.

# Mỗi lượt

## Bước 1 — Kiểm kê (không gọi mạng)
- Đếm backend thật trong code (không đếm entry `hasBackend: false`), đối chiếu `registry.json`, lệch thì sửa registry cho khớp code.
- Đếm `healthy` **theo kho**: nhóm nghi chung kho (vd họ `truyenqq*`, `nettruyen*`, `truyenfull*`) chỉ tính 1. Chưa chắc thì ghi nghi vấn vào `notes`, đừng tự gộp.

## Bước 2 — Tìm mới (việc chính của `MODE=discover`)
1. Đọc CHANGELOG, chọn 1–2 hướng dò **chưa dò hoặc dò lâu nhất** trong danh sách dưới.
2. Dùng WebSearch/WebFetch + GitHub lập danh sách ≥ 2×`TARGET` ứng viên. Loại ngay host đã có trong code hoặc registry (kể cả `rejected`).
3. Verify từng ứng viên qua 5 cửa bằng `curl` thật. Ghi cả nguồn đạt lẫn nguồn trượt.
4. Đủ `TARGET` nguồn đạt hoặc hết budget thì dừng.

Hướng dò (danh sách client/extension chỉ để lấy **host + endpoint**, không chép code):
- **me-truyen-tranh**
  - Nguồn tiếng Việt của client đọc truyện: `keiyoushi/extensions-source` (`src/vi/`), `kotatsu-parsers` (site tiếng Việt), source list của Aidoku/Paperback.
  - Site cùng engine repo đã có parser (xem `lib/services/`), giao diện họ NetTruyen/TopTruyen — rẻ để implement nhưng coi chừng cửa 2.
  - Site nhóm dịch tự host, site có API JSON riêng.
  - WebSearch: "đọc truyện tranh online", "manhwa vietsub", "truyện tranh mới cập nhật"… rồi lọc domain chưa có.
- **me-truyen-chu**
  - Extension/plugin truyện chữ VN trên GitHub: tìm `vbook-extensions`, `lnreader-plugins` (lọc plugin tiếng Việt).
  - Site dùng engine đã có parser: WordPress kiểu truyenfull, Madara (`lib/services/sources/madara/`).
  - Kho khác loại với nguồn hiện có (phần lớn là convert kiểu truyenfull): truyện **dịch**, light novel dịch, sáng tác Việt, kho chuyên thể loại (đam mỹ, ngôn tình…).
  - WebSearch: "đọc truyện chữ online", "truyện dịch full", "light novel tiếng Việt"…
- **me-phim** — API metadata & catalog (TMDB, OMDb, Trakt, Watchmode, Simkl), nguồn phim/CDN Việt kiểu `ophim`/`kkphim`/`nguonc`/`phimapi`, phụ đề Việt (OpenSubtitles & tương đương). Nhiều site phim VN xài chung API `ophim`-style → nhớ cửa 2, dễ dính mirror.
- **me-podcast** — RSS của đài/kênh VN (VOV, VnExpress, Spiderum, Vietcetera, Have A Sip…), directory có API công khai (Podcast Index, iTunes Search API, Listen Notes, Fyyd), OPML công khai. Ở repo này "1 nguồn" = 1 provider/directory hoặc 1 kênh có feed riêng ổn định, không tính 10 tập của cùng 1 kênh.

## Bước 3 — Health-check (budget nhỏ)
- `discover`: ≤ 5 nguồn có `lastCheckedAt` cũ nhất. `health`: tất cả, vẫn giữ luật per-host.
- Host lấy từ code (`host:` trong `<id>_backend.dart` / `<id>_site.dart`). **Không** đoán domain, **không** tin `baseUrl` trong registry.
- Lệnh chuẩn: `curl -s -L --connect-timeout 8 --max-time 25 -A "Mozilla/5.0" -o /dev/null -w '%{http_code} %{time_total}s %{url_effective}\n' <url>` — xem `url_effective` để bắt redirect sang host mới.
- 403 bot-check với curl thô ≠ chết → `degraded`.
- `dead` chỉ khi fail ở **3 lượt cách nhau ≥ 24h**. Mỗi lượt retry nguồn flaky tối đa 1 lần rồi đi tiếp, không đốt cả lượt vào 1 nguồn.
- Nguồn `dead` mà `inApp: true` → báo ngay, chỉ rõ file backend.

## Bước 4 — Ghi & báo
- `registry.json`: nguồn đạt → `healthy`, `inApp: false`, có `foundVia`. Ứng viên trượt → `rejected`, lý do trong `notes`.
- `CHANGELOG.md`: `## YYYY-MM-DD HH:mm — discover · hướng: <…>`, liệt kê đạt/trượt.
- Báo ngắn:
  - Nguồn mới đạt: `id` — host — đáng dùng vì sao (1 dòng).
  - Ứng viên trượt: `id` — lý do (mirror của X / JS challenge / cần login / ToS cấm / chết).
  - Hướng đã dò + hướng đề xuất cho lượt sau.
- `discover` **không được** báo "không có thay đổi" trống trơn: không tìm được thì liệt kê đã thử gì, trượt cửa nào. Chỉ `MODE=health` mới được báo 1 dòng khi không có gì đổi.

# Ràng buộc
- **Không commit**, không push. Làm xong báo, tao tự review.
- Không đổi nguồn mặc định/fallback của bất kỳ app nào. Không xoá nguồn cũ khỏi code — chết thì đánh dấu trong registry và báo.
- **Không bịa**: chưa gọi được thì `untested`, đừng ghi `healthy`. Không nhét nguồn rác cho đủ `TARGET` — thiếu thì nói thẳng, kèm danh sách đã thử.
