# moon-gtfs

纯 MoonBit、零 IO 依赖的 GTFS Schedule（静态时刻表）核心库：解析核心 8 个文件、
输出带文件/行号/规则码的校验诊断、回答「某站下一班车几点」，并规划直达/一次换乘路线。

A pure-MoonBit, IO-free core library for GTFS Schedule feeds: it parses the
eight core files, reports validation diagnostics with file/line/rule codes,
answers next-departure queries, and plans direct / one-transfer itineraries.

## 特性 / Features

- 核心 8 文件解析（agency / stops / routes / trips / stop_times / calendar /
  calendar_dates / frequencies），零第三方依赖，自带 RFC 4180 CSV 解析
  （引号、转义、内嵌逗号/换行、BOM、CRLF）。
  Parses the 8 core GTFS files with zero dependencies and a built-in
  RFC 4180 CSV reader.
- 校验：必填文件/列/值、主键重复、外键悬空（trips→routes/service、
  stop_times→trips/stops、frequencies→trips、routes→agency）、
  stop_sequence 重复/非正、到发时刻倒挂与沿途倒退、经纬度越界、
  calendar 日期区间与空服务、frequencies 窗口/班距。诊断带文件、行号、规则码。
  Validation covers required files/columns/values, duplicate keys, dangling
  foreign keys, stop-sequence and time monotonicity, coordinate ranges,
  calendar ranges, and frequency windows — each diagnostic carries file,
  line, and a stable rule code.
- 下一班查询处理三个易错点：跨夜班次（25:10:00 归属前一服务日）、
  calendar_dates 例外日（节假日增删）、frequencies 班距服务（exact_times=0 只给班距窗口、不编造确定时刻；exact_times=1 才展开为确定班次）。
  Next-departure queries handle after-midnight trips (25:10 belongs to the
  previous service day), calendar-date exceptions, and frequency-based service (exact_times=0 yields headway windows only,
  never invented exact times; exact_times=1 expands to exact trips).
- 路线规划：直达与一次换乘，按到达时间排序，含最小换乘时间；
  exact_times=0 班距服务无确定时刻，不参与规划（用班距窗口查询）。
  Itinerary planning: direct and one-transfer routes by earliest
  arrival, with a minimum connection time; headway-only service
  (exact_times=0) is excluded, as it has no exact times to plan on.
- 零 IO：库只吃「文件名 → 内容」的 Map，读文件/解 zip 由调用方负责，
  因此可在所有 MoonBit 后端运行与测试。
  IO-free: the library takes a filename→content map; file/zip handling is
  the caller's job, so it runs and tests on every MoonBit backend.

## 快速开始 / Quick start

```bash
moon run cmd/main   # 内嵌虚构示例 feed：校验报告 + 下一班列表
moon test           # 单元测试
```

示例输出 / Sample output:

```
== Example Metro (fictional sample feed) ==
stops=5 routes=2 trips=6 stop_times=18
validation: OK, no diagnostics

Next departures from Central Station (CTR), 2026-12-28 from 07:00:
  07:11:00  route R1  trip R-0700  -> University
  ...

Frequency-based service at Central Station (CTR) (exact_times=0: headway only, no scheduled times):
  every 10 min between 06:21:00 and 09:21:00  route B1  trip B-FREQ  -> Stadium
```

## 用法 / Usage

```moonbit
let files : Map[String, String] = Map([
  ("agency.txt", "..."),
  ("stops.txt", "..."),
  // routes.txt, trips.txt, stop_times.txt,
  // calendar.txt and/or calendar_dates.txt, frequencies.txt (optional)
])
let (feed, diags) = @gtfs.parse_and_validate(files)
for d in diags {
  println(d.file + ":" + d.line.to_string() + " [" + d.code + "] " + d.message)
}
let deps = @gtfs.next_departures(
  feed, "CTR", @gtfs.Date::make(2026, 12, 28), 7 * 3600, limit=5,
)
```

主要 API / Main API:

| 函数 Function | 说明 |
|---|---|
| `parse(files)` | 解析 8 文件 → `(Feed, Array[Diagnostic])` |
| `validate(feed)` | 跨文件校验 → `Array[Diagnostic]` |
| `parse_and_validate(files)` | 两者合一 |
| `service_active(feed, service_id, date)` | 某服务日是否运行（含例外日） |
| `next_departures(feed, stop_id, date, after_seconds, limit~)` | 下一班列表（仅确定时刻：普通班次与 exact_times=1） |
| `frequency_windows(feed, stop_id, date, after_seconds, limit~)` | exact_times=0 班距窗口（班距+起止，不含确定时刻） |
| `plan_trip(feed, from, to, date, after_seconds, limit~, min_transfer_seconds~)` | 直达/一次换乘路线规划（仅确定时刻班次） |
| `parse_gtfs_time` / `format_gtfs_time` | `25:10:00` ⇄ 服务日零点起秒数 |
| `parse_gtfs_date` / `weekday` / `add_days` | `YYYYMMDD` 与日期运算 |
| `sample_feed_files()` | 内嵌虚构示例 feed |

时刻一律以「服务日零点起秒数」表示，允许超过 24:00；
`Departure.departure_seconds` 相对查询日零点（跨夜车次的 `service_date`
为前一天，次日首班超过 86400）。
Times are seconds since service-day midnight and may exceed 24:00;
`Departure.departure_seconds` is relative to the query day, with
`service_date` naming the owning service day.

## 支持矩阵 / Support matrix

| 文件 File | 解析 Parse | 校验 Validate | 备注 Notes |
|---|---|---|---|
| agency / stops / routes / trips / stop_times | ✓ | ✓ | 必填 required |
| calendar | ✓ | ✓ | 与 calendar_dates 至少一个 at least one of the two |
| calendar_dates | ✓ | ✓ | 可选 optional |
| frequencies | ✓ | ✓ | 可选 optional |
| shapes / transfers / fares / pathways / … | — | — | 本期不做 out of scope（未知文件报 `unknown_file` 诊断） |
| GTFS-Realtime | — | — | 不做 out of scope |
| 路径规划/换乘 trip planning | — | — | 不做 out of scope |
| zip 解包/文件 IO | — | — | 调用方负责 caller's job |

## 设计取舍 / Design notes

- 为什么不读 zip/文件：库保持 IO-free，全后端可测；调用方负责 IO。
  Why no zip/file IO: keeps the library IO-free and testable everywhere.
- 解析不抛错：坏数据变成诊断，尽量返回部分 Feed，调用方决定容忍度。
  Parsing never throws: bad data becomes diagnostics and a partial feed.
- 性能只承诺示例量级：查询为线性扫描，真实大 feed 请在上层建索引。
  Performance is linear-scan, sized for correctness over scale; index
  large feeds in the caller if needed.

## 测试 / Tests

`moon test` — 覆盖 CSV 边界、时间/日期、解析诊断、每类校验规则、
周模式/例外日/exact_times 0 与 1 的区别/跨夜归属。
Covers CSV edges, time/date handling, parse diagnostics, every validation
rule family, and weekly/exception/frequency/overnight query cases.

## 许可证 / License

Apache-2.0。GTFS 为公开规范；示例数据（Example Metro）为自造虚构数据，
不含任何真实运营商数据。AI 辅助开发，设计与质量由作者把关并可解释。

Apache-2.0. GTFS is a public specification; the embedded Example Metro
sample data is fictional. AI-assisted development, with human-owned
design and quality.
