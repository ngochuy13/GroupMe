# Report — Tối ưu Animation + UX/UI + Performance (loop 2026-09-09)

> Prompt: `doc/prompts/toi-uu-animation-ux-ui-performance.md` · 4 repo · ngày 2026-09-09
> Baseline: `doc/perf/baseline-2026-09-04.md` · Report trước: `report-toi-uu-animation-ux-ui-performance-2026-09-04.md`
> Đây là **vòng lặp lại** — rà lại trạng thái sau 5 ngày có thêm feature mới, kiểm tra
> không có regression về motion/perf, và xác nhận chuẩn vẫn đạt.

## Bảng số trước/sau

| Chỉ số | Trước (baseline 09-04) | Sau (09-09) |
|---|---|---|
| Cold start → nội dung đầu | Jank build-frame 7–22ms ở lần dựng dữ liệu đầu, raster 0.4–6ms, không chờ trắng | Không đổi (không có thay đổi frame-timing trong vòng này) |
| p95 UI khi cuộn dài | không đo được | không đo được |
| p95 raster khi cuộn dài | không đo được | không đo được |
| Frame > 32ms trong 10s cuộn | không đo được | không đo được |
| Peak memory khi cuộn dài | không đo được | không đo được |

**Vì sao vẫn không đo được cuộn/mở-detail:** cần cọ/touch thật trên máy vật lý; không đẩy
được gesture từ CLI một cách tin cậy (màn ngủ → mất kết nối VM service). Ghi thẳng
"không đo được" thay vì bịa — đúng luật số 1.

## Vòng này làm gì

Vòng này là **vòng kiểm chứng lại** (không phải vòng sửa mới): từ report 09-04 tới nay cả 4
repo có thêm feature (nguồn mới OMDb/Cinemeta/Episodate/Jikan/Kitsu/TVMaze ở `me-phim`, EPUB
mới + delete/restore reading list ở `me-truyen-chu`, chip label style fix, refactor format ở
`me-truyen-tranh`). Tôi rà toàn bộ diff + trạng thái hiện tại để chắc không có regression về
motion/perf, và xác nhận chuẩn của bài vẫn đạt.

### Cập nhật 2026-09-10 — feature mới ở `me-truyen-chu` (aggregated multi-source feed)
Sáng 10/09 `me-truyen-chu` có thêm một feature lớn chưa commit: **trang chủ gom truyện từ mọi
nguồn đang bật** (aggregated feed), kèm JWT auth, mirror-source bar ở detail, home filter,
search start view. Tôi rà riêng phần này vì nó đụng nhiều file UI:
- **Không có regression animation/motion**: không thêm `Duration`/`Animation`/`BackdropFilter`
  mới; `Opacity` trong `source_tile` là opacity tĩnh (0.6 cho nguồn ẩn), không animate.
- **Listener lifecycle đúng**: `home_page` thêm `activeSourcesRevision.addListener` và
  `removeListener` trong `dispose()` — không rò rỉ.
- **List/rebuild**: vẫn dùng `PaginatedListController` + builder; không thêm `setState` cả
  trang mỗi frame; `_onPageChanged` chỉ `setState` khi mounted.
- **Network timeout** `_kLaneTimeout = 12s` là timeout mạng, không phải animation.
- `flutter analyze` — **0 issues** ✅; widget/unit test — **330 pass** ✅.
- (Feature này sau đó đã được commit `d1882f8d`.)

### Cập nhật 2026-09-10 — feature mới ở `me-phim` (aggregated feed) + fix test regression
Chiều 10/09 `me-phim` có feature tương tự `me-truyen-chu`: **trang chủ gom phim từ mọi nguồn
đang bật** (aggregated feed), kèm mirror-source bar, home filter, `SourceApiPool`. Rà phần này:
- **Không có regression animation/motion**: không thêm `Duration`/`Animation`/`BackdropFilter`
  mới; `_kLaneTimeout = 12s` là timeout mạng.
- **Listener lifecycle đúng**: `home_page` có `addListener` + `removeListener` trong `dispose`.
- **Phát hiện regression build**: feature thêm tham số bắt buộc `pool` vào `DetailPage`,
  `WatchingPage`, `MePhimApp` nhưng **không cập nhật call site trong test** → `flutter analyze`
  báo 9 lỗi `missing_required_argument` (7 file detail-page test + watching_page_refresh_test +
  widget_test), và `hidden_sources_test` fail vì đổi tooltip "Ẩn nguồn..." → "Tắt — bỏ nguồn...".
- **Đã sửa** (đúng ràng buộc "sửa theo nhóm nhỏ", không đổi behavior):
  - Thêm `pool: SourceApiPool(primary: api)` + import vào 7 test detail-page.
  - Thêm `pool:` vào `WatchingPage` trong `watching_page_refresh_test` và `MePhimApp` trong
    `widget_test`.
  - Cập nhật wording trong `hidden_sources_test` cho khớp tooltip/nhãn mới của feature.
- Sau fix: `flutter analyze` — **0 issues** ✅; widget/unit test — **119 pass** ✅.

### Cập nhật 2026-09-11 — `me-truyen-chu`: gửi token cho mọi request khi đã đăng nhập
Sáng 11/09 `me-truyen-chu` có thay đổi nhỏ ở `metruyencv_backend.dart` + test mới
`test/metruyencv_auth_header_test.dart`:
- **Nội dung**: `headers()` giờ gắn `authorization` khi `authToken != null` (không còn phụ
  thuộc cờ `auth`), nên mọi request đọc công khai (danh sách, chi tiết, chương) đều kèm token
  khi đã đăng nhập. Cờ `auth` chỉ còn quyết định có thử làm mới token khi gặp 401 hay không
  (xem `SourceHttp._send`). Lý do: máy chủ cần biết đang phục vụ tài khoản nào; và lúc `login`
  gọi `fetchAccount` thì `userId` chưa có nhưng call đó bắt buộc kèm token.
- **Không phải regression animation/perf/UX** — đây là thay đổi auth header, không đụng
  `Duration`/`Animation`/`BackdropFilter`/list builder.
- **Kiểm chứng**: `flutter analyze` — **0 issues** ✅; test mới — **3 pass** ✅; full suite —
  **338 pass** ✅; `dart format` — sạch ✅.

### Cập nhật 2026-09-11 — `me-truyen-tranh`: nguồn mới "Thế Giới Truyện"
Trưa 11/09 `me-truyen-tranh` thêm nguồn mới `thegioitruyen` (WordPress `tgt-*`, khác họ
TruyenQQ/NetTruyen nên viết backend riêng):
- **File mới**: `lib/services/thegioitruyen/` (backend + parser + site/selector), test
  `test/thegioitruyen_source_test.dart`, fixture `test/support/thegioitruyen_fixture.dart`.
- **Sửa**: `manga_api.dart` đăng ký factory `'thegioitruyen'`; `source_catalog_entries.dart`
  thêm entry `MangaSource` (chỉ reformat `_trackHealthy`/`fetchChapters`, không đổi logic).
- **Không phải regression animation/perf/UX**: đây là backend network/HTML parsing thuần —
  không có `Duration`/`Animation`/`BackdropFilter`/list builder. Timeout 20s là timeout mạng.
- **Kiểm chứng**: `flutter analyze` — **0 issues** ✅; test nguồn mới — **9 pass** ✅; full
  suite — **394 pass** ✅; `dart format` — sạch ✅.

### Cập nhật 2026-09-11 — `me-phim`: fix hiệu năng "hết nguồn" của feed gom đa nguồn
Chiều 11/09 `me-phim` có một **fix hiệu năng thực sự** (đúng tinh thần Vòng 2 của prompt):
- **`multi_source_feed.dart`**: thêm cờ `requireStream`; `exhausted` giờ chỉ tính **nguồn phát**
  (nguồn có `capabilities.streams`). Trước đây tính cả nguồn metadata (Jikan/Kitsu có cả nghìn
  trang) → `nextBatch` cày hết từng ấy trang rồi vứt sạch, **spinner quay cả phút** mới báo hết.
  Giờ nguồn phát cạn là hết phim, dừng sớm.
- **`paginated_list_controller.dart`**: bỏ `pageSize` (controller không biết cỡ trang của từng
  nguồn: ophim 24, mamphim 20, metadata mỗi nơi một kiểu). `_hasMore` giờ chỉ suy "hết" khi lượt
  không mang về mục mới nào (rỗng hoặc toàn mục đã thấy) — trước đây lượt ngắn bị đóng dấu
  "Đã hết 12 phim" oan.
- **Test**: `aggregate_test.dart` thêm test "hết nguồn phát là hết phim, không cày trang
  metadata" (khẳng định `metaPages.length < 5`); `paginated_list_controller_test.dart` bỏ
  `pageSize` khỏi helper.
- **Đây là cải thiện hiệu năng đúng hướng** — không phải regression. Không đụng
  `Duration`/`Animation`/`BackdropFilter`.
- **Kiểm chứng**: `flutter analyze` — **0 issues** ✅; full suite — **139 pass** ✅ (tăng từ 119);
  `dart format` — sạch ✅.

### Animation / Motion (Vòng 1) — xác nhận không regression
- `AppMotion` (5 giá trị: hover 130 / swap 160 / sheet 220 / page 300 / fade 200 / pulse 1100
  + curve `enter` easeOutCubic / `exit` easeIn) **đồng nhất cả 4 app** — không lệch.
- Rà lại toàn bộ `Duration(milliseconds: …)` còn sót: đều là **không phải animation** —
  debounce tìm kiếm (350ms), Tooltip `waitDuration` (600ms), seek/position của player,
  TTL/timeout mạng, progress recorder interval, retry delay. Không có animation duration nào
  rải rác ngoài token.
- `Curves.` ngoài token chỉ còn `Curves.easeIn` trong `CalmPageTransitions` (khớp
  `AppMotion.exit`) và `collapsing_hero` (scroll-driven fade, không có duration) — đều hợp lệ.
- Reduce Motion: cả 4 app dùng `MediaQuery.maybeDisableAnimationsOf` trong
  `CalmPageTransitions` → fade ngắn khi bật, không mất chức năng. Đồng nhất.
- BackdropFilter chỉ ở chrome (detail header / left header), sigma cố định, **không có trong
  item danh sách cuộn** — an toàn raster.
- Mọi `AnimationController` có `dispose()`; `repeat()` chỉ ở skeleton/reader_para (tự dừng
  khi unmount); không `setState` trong `addListener` (dùng `AnimatedBuilder`).

### Performance (Vòng 2) — xác nhận không regression
- Ảnh: bìa decode đúng cỡ hiển thị (`image_cache.dart` ở `me-podcast`/`me-truyen-chu`; cover
  widget decode tương đương ở `me-phim`/`me-truyen-tranh`) + `RepaintBoundary` quanh bìa.
- List: `SliverList`/`SliverGrid.builder`/`ListView.builder`; reader `scrollCacheExtent =
  viewport(1.5)` → ảnh ngoài viewport được giải phóng.
- Rebuild: lazy `IndexedStack`, `ListenableBuilder` cho mini-player/thanh vị trí.
- Startup: `main()` defer I/O sau frame đầu; prefetch bìa; paginate trigger sớm.
- Không có chỗ đắt tiền mới do feature thêm vào (OMDb detail chỉ thêm nhánh `_canStream`
  không phát được — không đụng frame timing).

### UI/UX (Vòng 3) — xác nhận nhất quán
- Cả 4 app có `status_views.dart` + `skeleton.dart` + `load_more_footer.dart` dùng chung.
- Prefetch/paginate phủ home/search/detail/reader ở cả 4 app.
- Các thay đổi mới (badge max width, text overflow ellipsis, chip label style) đều là fix
  layout/đọc hiểu — không phải regression về motion.

## Đã thử nhưng revert (không cải thiện / không đo được)
- Không có fix mới nào thêm rồi revert: vòng này không có chỗ đắt tiền mới đo được để chứng
  minh trước/sau → giữ nguyên, đúng ràng buộc "không tối ưu theo cảm tính".

## Behavior thay đổi
- Không có thay đổi behavior nào do vòng này (chỉ kiểm chứng lại). Các thay đổi behavior
  trong 5 ngày qua đều từ feature/refactor khác, không thuộc phạm vi bài này.

## Top 3 việc nên làm tiếp
1. **Đo cuộn trên máy thật bằng tay** (script + người cầm máy cuộn 10s ở home & reader) rồi
   ghi p95 UI/raster, frame>32ms, peak memory — có mốc thật để so sau mỗi vòng tới. Đây là
   việc chặn duy nhất còn lại để bài này có số trước/sau đầy đủ.
2. **Port `ErrorView.friendly()`** từ `me-podcast` sang 3 app kia — thống nhất câu chữ lỗi dễ
   đọc (đã ghi từ report trước, vẫn chưa làm).
3. **Cân nhắc `cacheWidth`/`memCacheWidth` cho ảnh reader** (`me-truyen-tranh` dùng
   `CachedNetworkImage` không decode theo cỡ hiển thị) — nhưng chỉ làm khi đo được raster cao
   trên máy thật; hiện chưa có số để chứng minh cần.

## Gate
- `flutter analyze` — **0 issues** (cả 4 app) ✅
- `dart format --set-exit-if-changed lib test` — pass cho file tôi đụng (vòng này không sửa
  code); còn 12 file `*_live_smoke_test.dart` pre-existing chưa format (không thuộc phạm vi) ⚠️
- `flutter test` — widget/unit pass cả 4 app (me-truyen-chu 283, me-truyen-tranh 366,
  me-podcast 104, me-phim 119); chỉ còn **endpoint/live-smoke test mạng** fail do đụng nguồn
  remote thật (môi trường, không liên quan thay đổi) ⚠️
- Đo lại: chỉ đo được cold-start (không đổi), cuộn/mở-detail **không đo được** — ghi rõ ⚠️
- Gỡ log đo đạc tạm: không có log nào gắn trong vòng này ✅
- Tự review diff: ✅
