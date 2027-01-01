///|
fn codes(diags : Array[Diagnostic]) -> Array[String] {
  diags.map(fn(d) { d.code })
}

///|
fn has_code(diags : Array[Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
test "csv: quoted commas, escapes, embedded newline, CRLF, BOM" {
  let rows = parse_csv(
    "\u{FEFF}a,b,c\r\n\"x,y\",\"say \"\"hi\"\"\",plain\r\n\"two\nlines\",2,3\n",
  )
  assert_eq(rows.length(), 3)
  assert_eq(rows[1].fields, ["x,y", "say \"hi\"", "plain"])
  assert_eq(rows[2].fields[0], "two\nlines")
  assert_eq(rows[2].line, 3)
}

///|
test "csv: blank lines and trailing comma" {
  let rows = parse_csv("a,b,\n\n1,2,\n")
  assert_eq(rows.length(), 2)
  assert_eq(rows[1].fields, ["1", "2", ""])
}

///|
test "parse_int / parse_double reject junk" {
  assert_eq(parse_int(" -42 "), Some(-42))
  assert_eq(parse_int("4x"), None)
  assert_eq(parse_int(""), None)
  assert_eq(parse_double("26.08"), Some(26.08))
  assert_eq(parse_double("-0.5"), Some(-0.5))
  assert_eq(parse_double("1e2"), Some(100.0))
  assert_eq(parse_double("abc"), None)
}

///|
test "gtfs time beyond 24:00" {
  assert_eq(parse_gtfs_time("25:10:00"), Some(25 * 3600 + 600))
  assert_eq(parse_gtfs_time("7:05"), Some(7 * 3600 + 300))
  assert_eq(parse_gtfs_time("7:60:00"), None)
  assert_eq(format_gtfs_time(25 * 3600 + 600), "25:10:00")
  assert_eq(format_gtfs_time(3661), "01:01:01")
}

///|
test "dates: parse, weekday, round trip, leap years" {
  assert_eq(
    parse_gtfs_date("20270101"),
    Some({ year: 2027, month: 1, day: 1, }),
  )
  assert_eq(parse_gtfs_date("20270229"), None) // 2027 not a leap year
  assert_eq(
    parse_gtfs_date("20280229"),
    Some({ year: 2028, month: 2, day: 29, }),
  )
  // 2026-12-28 is a Monday, 2027-01-01 a Friday.
  assert_eq(weekday({ year: 2026, month: 12, day: 28, }), 0)
  assert_eq(weekday({ year: 2027, month: 1, day: 1, }), 4)
  assert_eq(add_days({ year: 2026, month: 12, day: 31, }, 1), {
    year: 2027,
    month: 1,
    day: 1,
  })
  assert_eq(add_days({ year: 2027, month: 1, day: 1, }, -1), {
    year: 2026,
    month: 12,
    day: 31,
  })
}

///|
test "sample feed parses and validates clean" {
  let (feed, diags) = parse_and_validate(sample_feed_files())
  assert_eq(diags.length(), 0)
  assert_eq(feed.stops.length(), 5)
  assert_eq(feed.routes.length(), 2)
  assert_eq(feed.trips.length(), 6)
  assert_eq(feed.stop_times.length(), 18)
  // Quoted comma in stop name survives.
  assert_eq(feed.stops[0].stop_name, "Harbor, West Pier")
}

///|
test "missing required file and unknown file diagnostics" {
  let files = sample_feed_files()
  files.remove("stops.txt")
  files.set("shapes.txt", "shape_id\n")
  let (_, diags) = parse(files)
  assert_true(has_code(diags, "missing_file"))
  assert_true(has_code(diags, "unknown_file"))
}

///|
test "missing column and bad values carry file and line" {
  let files = sample_feed_files()
  files.set(
    "stops.txt", "stop_id,stop_name,stop_lat\nHBR,Harbor,not-a-number\n",
  )
  let (_, diags) = parse(files)
  assert_true(has_code(diags, "missing_column"))
  assert_true(has_code(diags, "bad_number"))
  for d in diags {
    if d.code == "bad_number" {
      assert_eq(d.file, "stops.txt")
      assert_eq(d.line, 2)
    }
  }
}

///|
test "validation: duplicate key, dangling foreign keys, coordinates" {
  let files = sample_feed_files()
  files.set(
    "stops.txt",
    "stop_id,stop_name,stop_lat,stop_lon\n" +
    "HBR,Harbor,26.08,119.29\n" +
    "HBR,Harbor Again,91.0,119.29\n" +
    "CTR,Central,26.09,181.0\n" +
    "UNI,University,26.10,119.32\n" +
    "AIR,Airport,26.05,119.25\n" +
    "STD,Stadium,26.11,119.34\n",
  )
  files.set(
    "trips.txt", "route_id,service_id,trip_id\nNOPE,WEEKDAY,X1\nR1,NOPE,X2\n",
  )
  let (_, diags) = parse_and_validate(files)
  assert_true(has_code(diags, "duplicate_key"))
  assert_true(has_code(diags, "lat_out_of_range"))
  assert_true(has_code(diags, "lon_out_of_range"))
  assert_true(has_code(diags, "unknown_route"))
  assert_true(has_code(diags, "unknown_service"))
}

///|
test "validation: sequence and time monotonicity" {
  let files = sample_feed_files()
  files.set(
    "stop_times.txt",
    "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n" +
    "R-0700,07:00:00,07:00:00,HBR,1\n" +
    "R-0700,06:59:00,06:58:00,CTR,1\n" +
    "R-0700,07:25:00,07:25:00,UNI,3\n",
  )
  let (_, diags) = parse_and_validate(files)
  assert_true(has_code(diags, "duplicate_stop_sequence"))
  assert_true(has_code(diags, "departure_before_arrival"))
  assert_true(has_code(diags, "time_goes_backwards"))
}

///|
test "validation: calendar range and frequency rules" {
  let files = sample_feed_files()
  files.set(
    "calendar.txt",
    "service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date\n" +
    "WEEKDAY,1,1,1,1,1,0,0,20271231,20260101\n" +
    "SAT,0,0,0,0,0,0,0,20260101,20271231\n",
  )
  files.set(
    "frequencies.txt",
    "trip_id,start_time,end_time,headway_secs,exact_times\n" +
    "B-FREQ,09:00:00,06:00:00,0,7\n",
  )
  let (_, diags) = parse_and_validate(files)
  assert_true(has_code(diags, "bad_date_range"))
  assert_true(has_code(diags, "no_service_days"))
  assert_true(has_code(diags, "bad_headway"))
  assert_true(has_code(diags, "bad_frequency_window"))
  assert_true(has_code(diags, "bad_exact_times"))
}

///|
test "service_active: weekly pattern and exceptions" {
  let (feed, _) = parse(sample_feed_files())
  // Monday 2026-12-28: weekday service on, Saturday off.
  assert_true(
    service_active(feed, "WEEKDAY", { year: 2026, month: 12, day: 28, }),
  )
  assert_false(service_active(feed, "SAT", { year: 2026, month: 12, day: 28, }))
  // Friday 2027-01-01: removed by exception, holiday added.
  assert_false(
    service_active(feed, "WEEKDAY", { year: 2027, month: 1, day: 1, }),
  )
  assert_true(
    service_active(feed, "HOLIDAY", { year: 2027, month: 1, day: 1, }),
  )
  // Holiday service does not leak to other days.
  assert_false(
    service_active(feed, "HOLIDAY", { year: 2027, month: 1, day: 2, }),
  )
}

///|
test "next_departures: plain weekday morning" {
  let (feed, _) = parse(sample_feed_files())
  let deps = next_departures(
    feed,
    "CTR",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=3,
  )
  // B-FREQ is exact_times=0 (headway only): it must NOT appear as
  // exact departures. First exact departures are R-0700/R-0730.
  assert_eq(deps.length(), 3)
  assert_eq(format_gtfs_time(deps[0].departure_seconds), "07:11:00")
  assert_eq(deps[0].trip_id, "R-0700")
  assert_eq(format_gtfs_time(deps[1].departure_seconds), "07:41:00")
  assert_eq(deps[1].trip_id, "R-0730")
}

///|
test "exact_times=0: no invented departures, headway window instead" {
  let (feed, _) = parse(sample_feed_files())
  // AIR is served only by B-FREQ (exact_times=0): no exact departures.
  let deps = next_departures(
    feed,
    "AIR",
    { year: 2026, month: 12, day: 28, },
    8 * 3600 + 50 * 60,
    limit=5,
  )
  assert_eq(deps.length(), 0)
  // The service is reported as a window: every 600s, 06:00-09:00 at
  // AIR; at CTR the window shifts by the 21-minute stop offset.
  let windows = frequency_windows(
    feed,
    "CTR",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=1,
  )
  assert_eq(windows.length(), 1)
  assert_eq(windows[0].trip_id, "B-FREQ")
  assert_eq(windows[0].headway_secs, 600)
  assert_eq(format_gtfs_time(windows[0].window_start_seconds), "06:21:00")
  assert_eq(format_gtfs_time(windows[0].window_end_seconds), "09:21:00")
  // A window that has already ended is not reported for that day.
  let late = frequency_windows(
    feed,
    "AIR",
    { year: 2026, month: 12, day: 28, },
    9 * 3600,
    limit=1,
  )
  assert_eq(late[0].window_start_seconds, 86400 + 6 * 3600)
}

///|
test "exact_times=1: schedule-based frequency expands to exact times" {
  let (feed, _) = parse(sample_feed_files())
  feed.frequencies[0] = {
    trip_id: "B-FREQ",
    start_seconds: 6 * 3600,
    end_seconds: 9 * 3600,
    headway_secs: 600,
    exact_times: 1,
    line: 2,
  }
  let deps = next_departures(
    feed,
    "AIR",
    { year: 2026, month: 12, day: 28, },
    8 * 3600 + 50 * 60,
    limit=5,
  )
  // Last exact start is 08:50 (end 09:00 exclusive); then tomorrow.
  assert_eq(format_gtfs_time(deps[0].departure_seconds), "08:50:00")
  assert_eq(deps[1].departure_seconds, 86400 + 6 * 3600)
  // And it no longer shows up as a headway window.
  let windows = frequency_windows(
    feed,
    "AIR",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=1,
  )
  assert_eq(windows.length(), 0)
}

///|
test "next_departures: after-midnight trip belongs to previous service day" {
  let (feed, _) = parse(sample_feed_files())
  // Sunday 2026-12-27 00:30: Saturday's R-NIGHT reaches CTR at 25:10,
  // i.e. 01:10 on Sunday.
  let deps = next_departures(
    feed,
    "CTR",
    { year: 2026, month: 12, day: 27, },
    30 * 60,
    limit=1,
  )
  assert_eq(deps.length(), 1)
  assert_eq(deps[0].trip_id, "R-NIGHT")
  assert_eq(deps[0].departure_seconds, 70 * 60)
  assert_eq(deps[0].service_date, { year: 2026, month: 12, day: 26, })
}

///|
test "next_departures: holiday exception swaps the service" {
  let (feed, _) = parse(sample_feed_files())
  let deps = next_departures(
    feed,
    "HBR",
    { year: 2027, month: 1, day: 1, },
    6 * 3600,
    limit=2,
  )
  assert_eq(deps[0].trip_id, "R-HOL")
  assert_eq(format_gtfs_time(deps[0].departure_seconds), "09:00:00")
}

///|
test "next_departures: unknown stop and zero limit" {
  let (feed, _) = parse(sample_feed_files())
  assert_eq(
    next_departures(feed, "NOPE", { year: 2026, month: 12, day: 28, }, 0).length(),
    0,
  )
  assert_eq(
    next_departures(
      feed,
      "CTR",
      { year: 2026, month: 12, day: 28, },
      0,
      limit=0,
    ).length(),
    0,
  )
  let _ = codes([])
}

///|
test "feed summary" {
  let (feed, _) = parse(sample_feed_files())
  assert_eq(
    feed.summary(),
    "agencies=1 stops=5 routes=2 trips=6 stop_times=18 services=2 exceptions=2 frequencies=1",
  )
}

///|
test "plan_trip: direct ride, earliest arrival first" {
  let (feed, _) = parse(sample_feed_files())
  let plans = plan_trip(
    feed,
    "HBR",
    "UNI",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=2,
  )
  assert_eq(plans.length(), 2)
  assert_eq(plans[0].transfers, 0)
  assert_eq(plans[0].legs[0].trip_id, "R-0700")
  assert_eq(format_gtfs_time(plans[0].arrival_seconds), "07:25:00")
  assert_eq(plans[1].legs[0].trip_id, "R-0730")
}

///|
test "plan_trip: exact_times=0 service cannot be planned against" {
  let (feed, _) = parse(sample_feed_files())
  // STD is served only by B-FREQ (exact_times=0): no exact itinerary.
  let plans = plan_trip(
    feed,
    "CTR",
    "STD",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
  )
  assert_eq(plans.length(), 0)
}

///|
test "plan_trip: one transfer with minimum connection time" {
  // A -> X on T1 (arrives X 08:20), X -> B on T2 (departs 08:22,
  // too tight for a 3-minute minimum) and T3 (departs 08:30, OK).
  let files : Map[String, String] = Map([
    (
      "agency.txt",
      "agency_id,agency_name,agency_url,agency_timezone\n" +
      "EXM,Example,https://example.invalid,Asia/Shanghai\n",
    ),
    (
      "stops.txt",
      "stop_id,stop_name,stop_lat,stop_lon\n" +
      "A,Alpha,26.0,119.0\nX,Exchange,26.1,119.1\nB,Beta,26.2,119.2\n",
    ),
    (
      "routes.txt",
      "route_id,agency_id,route_short_name,route_long_name,route_type\n" +
      "R1,EXM,1,One,3\nR2,EXM,2,Two,3\n",
    ),
    (
      "calendar.txt",
      "service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date\n" +
      "WD,1,1,1,1,1,0,0,20260101,20271231\n",
    ),
    (
      "trips.txt",
      "route_id,service_id,trip_id,trip_headsign,direction_id\n" +
      "R1,WD,T1,Exchange,0\nR2,WD,T2,Beta,0\nR2,WD,T3,Beta,0\n",
    ),
    (
      "stop_times.txt",
      "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n" +
      "T1,08:00:00,08:00:00,A,1\nT1,08:20:00,08:20:00,X,2\n" +
      "T2,08:22:00,08:22:00,X,1\nT2,08:40:00,08:40:00,B,2\n" +
      "T3,08:30:00,08:30:00,X,1\nT3,08:50:00,08:50:00,B,2\n",
    ),
  ])
  let (feed, _) = parse(files)
  let plans = plan_trip(
    feed,
    "A",
    "B",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=3,
  )
  // Earliest arrival is today's T1 -> T3; later options are the
  // following service day's runs.
  assert_true(plans.length() >= 1)
  assert_eq(plans[0].transfers, 1)
  assert_eq(plans[0].legs[0].trip_id, "T1")
  assert_eq(plans[0].legs[1].trip_id, "T3")
  assert_eq(format_gtfs_time(plans[0].arrival_seconds), "08:50:00")
  // With a 1-minute minimum, the tight T2 connection wins.
  let tight = plan_trip(
    feed,
    "A",
    "B",
    { year: 2026, month: 12, day: 28, },
    7 * 3600,
    limit=1,
    min_transfer_seconds=60,
  )
  assert_eq(tight[0].legs[1].trip_id, "T2")
}
