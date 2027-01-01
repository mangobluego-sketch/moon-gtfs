///|
/// Demo: validate the embedded fictional feed and print next departures.
/// Run with `moon run cmd/main` from the project root.
fn main {
  let (feed, diags) = @gtfs.parse_and_validate(@gtfs.sample_feed_files())
  println("== Example Metro (fictional sample feed) ==")
  println(
    "stops=" +
    feed.stops.length().to_string() +
    " routes=" +
    feed.routes.length().to_string() +
    " trips=" +
    feed.trips.length().to_string() +
    " stop_times=" +
    feed.stop_times.length().to_string(),
  )
  if diags.length() == 0 {
    println("validation: OK, no diagnostics")
  } else {
    println("validation: " + diags.length().to_string() + " diagnostic(s)")
    for d in diags {
      println(
        "  " +
        d.file +
        ":" +
        d.line.to_string() +
        " [" +
        d.code +
        "] " +
        d.message,
      )
    }
  }
  let monday = @gtfs.Date::make(2026, 12, 28)
  println(
    "\nNext departures from Central Station (CTR), " +
    @gtfs.format_date(monday) +
    " from 07:00:",
  )
  for dep in @gtfs.next_departures(feed, "CTR", monday, 7 * 3600, limit=5) {
    println(
      "  " +
      @gtfs.format_gtfs_time(dep.departure_seconds) +
      "  route " +
      dep.route_id +
      "  trip " +
      dep.trip_id +
      "  -> " +
      dep.headsign,
    )
  }
  println(
    "\nFrequency-based service at Central Station (CTR) " +
    "(exact_times=0: headway only, no scheduled times):",
  )
  for w in @gtfs.frequency_windows(feed, "CTR", monday, 7 * 3600, limit=1) {
    println(
      "  every " +
      (w.headway_secs / 60).to_string() +
      " min between " +
      @gtfs.format_gtfs_time(w.window_start_seconds) +
      " and " +
      @gtfs.format_gtfs_time(w.window_end_seconds) +
      "  route " +
      w.route_id +
      "  trip " +
      w.trip_id +
      "  -> " +
      w.headsign,
    )
  }
  let sunday = @gtfs.Date::make(2026, 12, 27)
  println(
    "\nAfter midnight at Central Station, " +
    @gtfs.format_date(sunday) +
    " from 00:30 (Saturday service still running):",
  )
  for dep in @gtfs.next_departures(feed, "CTR", sunday, 30 * 60, limit=3) {
    println(
      "  " +
      @gtfs.format_gtfs_time(dep.departure_seconds) +
      "  route " +
      dep.route_id +
      "  trip " +
      dep.trip_id +
      "  (service day " +
      @gtfs.format_date(dep.service_date) +
      ")",
    )
  }
  let new_year = @gtfs.Date::make(2027, 1, 1)
  println(
    "\nHoliday service from Harbor (HBR), " +
    @gtfs.format_date(new_year) +
    " from 06:00:",
  )
  for dep in @gtfs.next_departures(feed, "HBR", new_year, 6 * 3600, limit=3) {
    println(
      "  " +
      @gtfs.format_gtfs_time(dep.departure_seconds) +
      "  route " +
      dep.route_id +
      "  trip " +
      dep.trip_id +
      "  -> " +
      dep.headsign,
    )
  }

  println(
    "\nItinerary Harbor (HBR) -> University (UNI), " +
    @gtfs.format_date(monday) +
    " from 07:00:",
  )
  for plan in @gtfs.plan_trip(feed, "HBR", "UNI", monday, 7 * 3600, limit=2) {
    let mut line = "  "
    for i, leg in plan.legs {
      if i > 0 {
        line = line + "  transfer -> "
      }
      line = line +
        @gtfs.format_gtfs_time(leg.departure_seconds) +
        " " +
        leg.from_stop_id +
        " -> " +
        @gtfs.format_gtfs_time(leg.arrival_seconds) +
        " " +
        leg.to_stop_id +
        " (route " +
        leg.route_id +
        ")"
    }
    println(line)
  }
}
