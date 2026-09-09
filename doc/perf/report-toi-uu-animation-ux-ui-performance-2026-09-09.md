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
