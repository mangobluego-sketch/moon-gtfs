///|
/// Parse the eight core GTFS Schedule files from an in-memory
/// filename -> content map. The library does no IO: reading files or
/// unzipping a feed is the caller's job, which keeps this usable and
/// testable on every MoonBit backend.
///
/// Required files: agency.txt, stops.txt, routes.txt, trips.txt,
/// stop_times.txt, and at least one of calendar.txt / calendar_dates.txt.
/// calendar_dates.txt and frequencies.txt are optional. Unknown files
/// are reported as `unknown_file` diagnostics, never errors.

///|
fn diag(
  file : String,
  line : Int32,
  code : String,
  message : String,
) -> Diagnostic {
  { file, line, code, message, }
}

///|
/// Header-indexed view of one GTFS file.
priv struct Table {
  file : String
  columns : Map[String, Int32]
  rows : Array[CsvRow]
}

///|
fn Table::get(self : Table, row : CsvRow, column : String) -> String {
  match self.columns.get(column) {
    Some(idx) => if idx < row.fields.length() { row.fields[idx] } else { "" }
    None => ""
  }
}

///|
fn load_table(
  files : Map[String, String],
  file : String,
  required_columns : Array[String],
  diags : Array[Diagnostic],
) -> Table? {
  guard files.get(file) is Some(content) else { return None }
  let rows = parse_csv(content)
  if rows.length() == 0 {
    diags.push(diag(file, 0, "empty_file", file + " has no header row"))
    return Some({ file, columns: Map([]), rows: [], })
  }
  let columns : Map[String, Int32] = Map([])
  for i, name in rows[0].fields {
    if columns.contains(name) {
      diags.push(
        diag(file, rows[0].line, "duplicate_column", "duplicate column " + name),
      )
    } else {
      columns.set(name, i)
    }
  }
  for col in required_columns {
    if !columns.contains(col) {
      diags.push(
        diag(
          file,
          rows[0].line,
          "missing_column",
          file + " is missing required column " + col,
        ),
      )
    }
  }
  let data : Array[CsvRow] = []
  for i = 1; i < rows.length(); i = i + 1 {
    if rows[i].fields.length() != rows[0].fields.length() {
      diags.push(
        diag(
          file,
          rows[i].line,
          "field_count",
          "expected " +
          rows[0].fields.length().to_string() +
          " fields, got " +
          rows[i].fields.length().to_string(),
        ),
      )
    }
    data.push(rows[i])
  }
  Some({ file, columns, rows: data, })
}

///|
fn req_string(
  table : Table,
  row : CsvRow,
  column : String,
  diags : Array[Diagnostic],
) -> String {
  let v = table.get(row, column)
  if v == "" {
    diags.push(
      diag(
        table.file,
        row.line,
        "missing_value",
        "required field " + column + " is empty",
      ),
    )
  }
  v
}

///|
fn opt_int(
  table : Table,
  row : CsvRow,
  column : String,
  default : Int32,
  diags : Array[Diagnostic],
) -> Int32 {
  let v = table.get(row, column)
  if v == "" {
    return default
  }
  match parse_int(v) {
    Some(n) => n
    None => {
      diags.push(
        diag(
          table.file,
          row.line,
          "bad_int",
          column + " is not an integer: " + v,
        ),
      )
      default
    }
  }
}

///|
fn req_double(
  table : Table,
  row : CsvRow,
  column : String,
  diags : Array[Diagnostic],
) -> Double {
  let v = table.get(row, column)
  match parse_double(v) {
    Some(n) => n
    None => {
      diags.push(
        diag(
          table.file,
          row.line,
          "bad_number",
          column + " is not a number: " + v,
        ),
      )
      0.0
    }
  }
}

///|
fn opt_time(
  table : Table,
  row : CsvRow,
  column : String,
  diags : Array[Diagnostic],
) -> Int32 {
  let v = table.get(row, column)
  if v == "" {
    return -1
  }
  match parse_gtfs_time(v) {
    Some(n) => n
    None => {
      diags.push(
        diag(
          table.file,
          row.line,
          "bad_time",
          column + " is not a GTFS time: " + v,
        ),
      )
      -1
    }
  }
}

///|
fn req_date(
  table : Table,
  row : CsvRow,
  column : String,
  diags : Array[Diagnostic],
) -> Date {
  let v = table.get(row, column)
  match parse_gtfs_date(v) {
    Some(d) => d
    None => {
      diags.push(
        diag(
          table.file,
          row.line,
          "bad_date",
          column + " is not a YYYYMMDD date: " + v,
        ),
      )
      { year: 1970, month: 1, day: 1, }
    }
  }
}

///|
fn flag(
  table : Table,
  row : CsvRow,
  column : String,
  diags : Array[Diagnostic],
) -> Bool {
  let v = table.get(row, column)
  if v == "1" {
    true
  } else if v == "0" || v == "" {
    false
  } else {
    diags.push(
      diag(
        table.file,
        row.line,
        "bad_flag",
        column + " must be 0 or 1, got " + v,
      ),
    )
    false
  }
}

///|
pub fn known_files() -> Array[String] {
  [
    "agency.txt", "stops.txt", "routes.txt", "trips.txt", "stop_times.txt", "calendar.txt",
    "calendar_dates.txt", "frequencies.txt",
  ]
}

///|
/// Parse a feed. Always returns a (possibly partial) Feed plus every
/// diagnostic found; callers decide what severity they tolerate.
pub fn parse(files : Map[String, String]) -> (Feed, Array[Diagnostic]) {
  let diags : Array[Diagnostic] = []
  let known = known_files()
  for name in files.keys() {
    let mut found = false
    for k in known {
      if k == name {
        found = true
      }
    }
    if !found {
      diags.push(
        diag(name, 0, "unknown_file", name + " is not parsed by moon-gtfs"),
      )
    }
  }
  let feed = Feed::empty()
  // agency.txt
  match
    load_table(
      files,
      "agency.txt",
      ["agency_name", "agency_url", "agency_timezone"],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.agencies.push({
          agency_id: t.get(row, "agency_id"),
          agency_name: req_string(t, row, "agency_name", diags),
          agency_url: req_string(t, row, "agency_url", diags),
          agency_timezone: req_string(t, row, "agency_timezone", diags),
          line: row.line,
        })
      }
    None =>
      diags.push(
        diag("agency.txt", 0, "missing_file", "agency.txt is required"),
      )
  }
  // stops.txt
  match
    load_table(
      files,
      "stops.txt",
      ["stop_id", "stop_name", "stop_lat", "stop_lon"],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.stops.push({
          stop_id: req_string(t, row, "stop_id", diags),
          stop_name: req_string(t, row, "stop_name", diags),
          stop_lat: req_double(t, row, "stop_lat", diags),
          stop_lon: req_double(t, row, "stop_lon", diags),
          line: row.line,
        })
      }
    None =>
      diags.push(diag("stops.txt", 0, "missing_file", "stops.txt is required"))
  }
  // routes.txt
  match load_table(files, "routes.txt", ["route_id", "route_type"], diags) {
    Some(t) =>
      for row in t.rows {
        feed.routes.push({
          route_id: req_string(t, row, "route_id", diags),
          agency_id: t.get(row, "agency_id"),
          route_short_name: t.get(row, "route_short_name"),
          route_long_name: t.get(row, "route_long_name"),
          route_type: opt_int(t, row, "route_type", -1, diags),
          line: row.line,
        })
      }
    None =>
      diags.push(
        diag("routes.txt", 0, "missing_file", "routes.txt is required"),
      )
  }
  // trips.txt
  match
    load_table(files, "trips.txt", ["route_id", "service_id", "trip_id"], diags) {
    Some(t) =>
      for row in t.rows {
        feed.trips.push({
          route_id: req_string(t, row, "route_id", diags),
          service_id: req_string(t, row, "service_id", diags),
          trip_id: req_string(t, row, "trip_id", diags),
          trip_headsign: t.get(row, "trip_headsign"),
          direction_id: opt_int(t, row, "direction_id", -1, diags),
          line: row.line,
        })
      }
    None =>
      diags.push(diag("trips.txt", 0, "missing_file", "trips.txt is required"))
  }
  // stop_times.txt
  match
    load_table(
      files,
      "stop_times.txt",
      ["trip_id", "arrival_time", "departure_time", "stop_id", "stop_sequence"],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.stop_times.push({
          trip_id: req_string(t, row, "trip_id", diags),
          arrival_seconds: opt_time(t, row, "arrival_time", diags),
          departure_seconds: opt_time(t, row, "departure_time", diags),
          stop_id: req_string(t, row, "stop_id", diags),
          stop_sequence: opt_int(t, row, "stop_sequence", -1, diags),
          line: row.line,
        })
      }
    None =>
      diags.push(
        diag("stop_times.txt", 0, "missing_file", "stop_times.txt is required"),
      )
  }
  // calendar.txt (optional if calendar_dates.txt present)
  let has_calendar = files.contains("calendar.txt")
  let has_calendar_dates = files.contains("calendar_dates.txt")
  if !has_calendar && !has_calendar_dates {
    diags.push(
      diag(
        "calendar.txt", 0, "missing_file", "one of calendar.txt / calendar_dates.txt is required",
      ),
    )
  }
  match
    load_table(
      files,
      "calendar.txt",
      [
        "service_id", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
        "sunday", "start_date", "end_date",
      ],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.calendar.push({
          service_id: req_string(t, row, "service_id", diags),
          monday: flag(t, row, "monday", diags),
          tuesday: flag(t, row, "tuesday", diags),
          wednesday: flag(t, row, "wednesday", diags),
          thursday: flag(t, row, "thursday", diags),
          friday: flag(t, row, "friday", diags),
          saturday: flag(t, row, "saturday", diags),
          sunday: flag(t, row, "sunday", diags),
          start_date: req_date(t, row, "start_date", diags),
          end_date: req_date(t, row, "end_date", diags),
          line: row.line,
        })
      }
    None => ()
  }
  // calendar_dates.txt (optional)
  match
    load_table(
      files,
      "calendar_dates.txt",
      ["service_id", "date", "exception_type"],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.calendar_dates.push({
          service_id: req_string(t, row, "service_id", diags),
          date: req_date(t, row, "date", diags),
          exception_type: opt_int(t, row, "exception_type", -1, diags),
          line: row.line,
        })
      }
    None => ()
  }
  // frequencies.txt (optional)
  match
    load_table(
      files,
      "frequencies.txt",
      ["trip_id", "start_time", "end_time", "headway_secs"],
      diags,
    ) {
    Some(t) =>
      for row in t.rows {
        feed.frequencies.push({
          trip_id: req_string(t, row, "trip_id", diags),
          start_seconds: opt_time(t, row, "start_time", diags),
          end_seconds: opt_time(t, row, "end_time", diags),
          headway_secs: opt_int(t, row, "headway_secs", -1, diags),
          exact_times: opt_int(t, row, "exact_times", 0, diags),
          line: row.line,
        })
      }
    None => ()
  }
  (feed, diags)
}
