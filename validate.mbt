///|
/// Cross-file validation: primary keys, foreign keys, stop-sequence and
/// time monotonicity, coordinate ranges, calendar ranges, frequencies.
/// Every diagnostic carries file + line + a stable rule code.

///|
fn check_unique(
  ids : Array[(String, Int32)],
  file : String,
  what : String,
  diags : Array[Diagnostic],
) -> Map[String, Bool] {
  let seen : Map[String, Bool] = Map([])
  for pair in ids {
    let (id, line) = pair
    if id == "" {
      continue
    }
    if seen.contains(id) {
      diags.push(
        diag(file, line, "duplicate_key", "duplicate " + what + " " + id),
      )
    } else {
      seen.set(id, true)
    }
  }
  seen
}

///|
pub fn validate(feed : Feed) -> Array[Diagnostic] {
  let diags : Array[Diagnostic] = []
  let agency_ids = check_unique(
    feed.agencies.map(fn(a) { (a.agency_id, a.line) }),
    "agency.txt",
    "agency_id",
    diags,
  )
  let stop_ids = check_unique(
    feed.stops.map(fn(s) { (s.stop_id, s.line) }),
    "stops.txt",
    "stop_id",
    diags,
  )
  let route_ids = check_unique(
    feed.routes.map(fn(r) { (r.route_id, r.line) }),
    "routes.txt",
    "route_id",
    diags,
  )
  let trip_ids = check_unique(
    feed.trips.map(fn(t) { (t.trip_id, t.line) }),
    "trips.txt",
    "trip_id",
    diags,
  )
  let service_ids = check_unique(
    feed.calendar.map(fn(c) { (c.service_id, c.line) }),
    "calendar.txt",
    "service_id",
    diags,
  )
  for e in feed.calendar_dates {
    service_ids.set(e.service_id, true)
  }
  // Coordinates.
  for s in feed.stops {
    if s.stop_lat < -90.0 || s.stop_lat > 90.0 {
      diags.push(
        diag(
          "stops.txt",
          s.line,
          "lat_out_of_range",
          "stop_lat out of [-90, 90] for " + s.stop_id,
        ),
      )
    }
    if s.stop_lon < -180.0 || s.stop_lon > 180.0 {
      diags.push(
        diag(
          "stops.txt",
          s.line,
          "lon_out_of_range",
          "stop_lon out of [-180, 180] for " + s.stop_id,
        ),
      )
    }
  }
  // Routes -> agency (only when agency_id is given and agencies have ids).
  for r in feed.routes {
    if r.agency_id != "" &&
      agency_ids.length() > 0 &&
      !agency_ids.contains(r.agency_id) {
      diags.push(
        diag(
          "routes.txt",
          r.line,
          "unknown_agency",
          "route " + r.route_id + " references unknown agency " + r.agency_id,
        ),
      )
    }
    if r.route_short_name == "" && r.route_long_name == "" {
      diags.push(
        diag(
          "routes.txt",
          r.line,
          "missing_route_name",
          "route " + r.route_id + " has neither short nor long name",
        ),
      )
    }
    if r.route_type < 0 || r.route_type > 12 {
      diags.push(
        diag(
          "routes.txt",
          r.line,
          "bad_route_type",
          "route_type out of range for " + r.route_id,
        ),
      )
    }
  }
  // Trips -> routes / services.
  for t in feed.trips {
    if !route_ids.contains(t.route_id) {
      diags.push(
        diag(
          "trips.txt",
          t.line,
          "unknown_route",
          "trip " + t.trip_id + " references unknown route " + t.route_id,
        ),
      )
    }
    if !service_ids.contains(t.service_id) {
      diags.push(
        diag(
          "trips.txt",
          t.line,
          "unknown_service",
          "trip " + t.trip_id + " references unknown service " + t.service_id,
        ),
      )
    }
  }
  // Calendar ranges and empty services.
  for c in feed.calendar {
    if date_to_days(c.end_date) < date_to_days(c.start_date) {
      diags.push(
        diag(
          "calendar.txt",
          c.line,
          "bad_date_range",
          "end_date before start_date for service " + c.service_id,
        ),
      )
    }
    if !(c.monday ||
      c.tuesday ||
      c.wednesday ||
      c.thursday ||
      c.friday ||
      c.saturday ||
      c.sunday) {
      diags.push(
        diag(
          "calendar.txt",
          c.line,
          "no_service_days",
          "service " + c.service_id + " runs on no weekday",
        ),
      )
    }
  }
  for e in feed.calendar_dates {
    if e.exception_type != 1 && e.exception_type != 2 {
      diags.push(
        diag(
          "calendar_dates.txt",
          e.line,
          "bad_exception_type",
          "exception_type must be 1 or 2 for service " + e.service_id,
        ),
      )
    }
  }
  // Stop times: foreign keys, per-trip sequence/time monotonicity.
  let by_trip : Map[String, Array[StopTime]] = Map([])
  for st in feed.stop_times {
    if !trip_ids.contains(st.trip_id) {
      diags.push(
        diag(
          "stop_times.txt",
          st.line,
          "unknown_trip",
          "stop_time references unknown trip " + st.trip_id,
        ),
      )
    }
    if !stop_ids.contains(st.stop_id) {
      diags.push(
        diag(
          "stop_times.txt",
          st.line,
          "unknown_stop",
          "stop_time references unknown stop " + st.stop_id,
        ),
      )
    }
    if st.arrival_seconds >= 0 &&
      st.departure_seconds >= 0 &&
      st.departure_seconds < st.arrival_seconds {
      diags.push(
        diag(
          "stop_times.txt",
          st.line,
          "departure_before_arrival",
          "departure before arrival on trip " + st.trip_id,
        ),
      )
    }
    match by_trip.get(st.trip_id) {
      Some(list) => list.push(st)
      None => by_trip.set(st.trip_id, [st])
    }
  }
  for trip_id, list in by_trip.iter2() {
    let sorted = list.copy()
    sorted.sort_by(fn(a, b) { a.stop_sequence - b.stop_sequence })
    let mut prev_seq = -1
    let mut prev_time = -1
    for st in sorted {
      if st.stop_sequence <= 0 {
        diags.push(
          diag(
            "stop_times.txt",
            st.line,
            "bad_stop_sequence",
            "stop_sequence must be positive on trip " + trip_id,
          ),
        )
      }
      if st.stop_sequence == prev_seq {
        diags.push(
          diag(
            "stop_times.txt",
            st.line,
            "duplicate_stop_sequence",
            "duplicate stop_sequence " +
            st.stop_sequence.to_string() +
            " on trip " +
            trip_id,
          ),
        )
      }
      prev_seq = st.stop_sequence
      let t = if st.departure_seconds >= 0 {
        st.departure_seconds
      } else {
        st.arrival_seconds
      }
      if t >= 0 && prev_time >= 0 && t < prev_time {
        diags.push(
          diag(
            "stop_times.txt",
            st.line,
            "time_goes_backwards",
            "times decrease along trip " + trip_id,
          ),
        )
      }
      if t >= 0 {
        prev_time = t
      }
    }
    if sorted.length() < 2 {
      diags.push(
        diag(
          "stop_times.txt",
          sorted[0].line,
          "trip_too_short",
          "trip " + trip_id + " has fewer than two stop_times",
        ),
      )
    }
  }
  for t in feed.trips {
    if !by_trip.contains(t.trip_id) {
      diags.push(
        diag(
          "trips.txt",
          t.line,
          "trip_without_stop_times",
          "trip " + t.trip_id + " has no stop_times",
        ),
      )
    }
  }
  // Frequencies.
  for f in feed.frequencies {
    if !trip_ids.contains(f.trip_id) {
      diags.push(
        diag(
          "frequencies.txt",
          f.line,
          "unknown_trip",
          "frequency references unknown trip " + f.trip_id,
        ),
      )
    }
    if f.headway_secs <= 0 {
      diags.push(
        diag(
          "frequencies.txt",
          f.line,
          "bad_headway",
          "headway_secs must be positive for trip " + f.trip_id,
        ),
      )
    }
    if f.start_seconds < 0 || f.end_seconds < f.start_seconds {
      diags.push(
        diag(
          "frequencies.txt",
          f.line,
          "bad_frequency_window",
          "end_time before start_time for trip " + f.trip_id,
        ),
      )
    }
    if f.exact_times != 0 && f.exact_times != 1 {
      diags.push(
        diag(
          "frequencies.txt",
          f.line,
          "bad_exact_times",
          "exact_times must be 0 or 1 for trip " + f.trip_id,
        ),
      )
    }
  }
  diags
}

///|
/// Convenience: parse + validate in one call.
pub fn parse_and_validate(
  files : Map[String, String],
) -> (Feed, Array[Diagnostic]) {
  let (feed, diags) = parse(files)
  for d in validate(feed) {
    diags.push(d)
  }
  (feed, diags)
}
