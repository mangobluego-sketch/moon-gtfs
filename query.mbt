///|
/// Service-day logic and next-departure queries.

///|
/// Is `service_id` active on `date`? calendar.txt weekly pattern and
/// date range first, then calendar_dates.txt exceptions override:
/// exception_type 1 adds, 2 removes. A service defined only in
/// calendar_dates.txt is active exactly on its added dates.
pub fn service_active(feed : Feed, service_id : String, date : Date) -> Bool {
  let mut active = false
  for c in feed.calendar {
    if c.service_id == service_id {
      let days = date_to_days(date)
      if days >= date_to_days(c.start_date) && days <= date_to_days(c.end_date) {
        active = match weekday(date) {
          0 => c.monday
          1 => c.tuesday
          2 => c.wednesday
          3 => c.thursday
          4 => c.friday
          5 => c.saturday
          _ => c.sunday
        }
      }
    }
  }
  for e in feed.calendar_dates {
    if e.service_id == service_id && e.date == date {
      if e.exception_type == 1 {
        active = true
      } else if e.exception_type == 2 {
        active = false
      }
    }
  }
  active
}

///|
/// Next departures from `stop_id` on `date` at/after `after_seconds`
/// (seconds since that day's midnight), at most `limit` of them.
///
/// Handles the three ways GTFS hides a departure:
/// - after-midnight trips: a 25:10:00 departure belongs to the previous
///   service day, so querying 00:30 also looks at yesterday's service;
/// - calendar_dates exceptions (holidays added/removed);
/// - frequencies.txt with exact_times=1 (schedule-based): the trip
///   repeats every headway_secs at exact times, each stop_time offset
///   from the trip's first departure.
///
/// frequencies.txt with exact_times=0 is frequency-based service:
/// GTFS defines only a headway, not scheduled times, so it is NOT
/// expanded into departures here (that would invent exact times the
/// feed does not promise). Query it with frequency_windows instead.
///
/// Departure.departure_seconds is relative to the query day's midnight,
/// so a still-running overnight trip can be > after_seconds while its
/// service_date is yesterday, and tomorrow's first train exceeds 86400.
pub fn next_departures(
  feed : Feed,
  stop_id : String,
  date : Date,
  after_seconds : Int32,
  limit~ : Int32 = 5,
) -> Array[Departure] {
  let out : Array[Departure] = []
  if limit <= 0 {
    return out
  }
  // Trip lookup and per-trip first departure (for frequency offsets).
  let trips : Map[String, Trip] = Map([])
  for t in feed.trips {
    trips.set(t.trip_id, t)
  }
  let first_dep : Map[String, Int32] = Map([])
  for st in feed.stop_times {
    let dep = if st.departure_seconds >= 0 {
      st.departure_seconds
    } else {
      st.arrival_seconds
    }
    if dep >= 0 {
      match first_dep.get(st.trip_id) {
        Some(cur) => if dep < cur { first_dep.set(st.trip_id, dep) }
        None => first_dep.set(st.trip_id, dep)
      }
    }
  }
  let freq_by_trip : Map[String, Array[Frequency]] = Map([])
  for f in feed.frequencies {
    match freq_by_trip.get(f.trip_id) {
      Some(list) => list.push(f)
      None => freq_by_trip.set(f.trip_id, [f])
    }
  }
  // Service days to consider: yesterday (overnight), today, tomorrow
  // (so "next train" still answers late in the evening).
  for offset in [-1, 0, 1] {
    let service_date = add_days(date, offset)
    let day_shift = offset * 86400
    for st in feed.stop_times {
      if st.stop_id != stop_id {
        continue
      }
      let dep = if st.departure_seconds >= 0 {
        st.departure_seconds
      } else {
        st.arrival_seconds
      }
      if dep < 0 {
        continue
      }
      guard trips.get(st.trip_id) is Some(trip) else { continue }
      if !service_active(feed, trip.service_id, service_date) {
        continue
      }
      match freq_by_trip.get(st.trip_id) {
        Some(freqs) => {
          // Frequency trip: stop_time is a template; real departures are
          // start + k*headway + (dep - first_dep), while start+k*headway
          // stays within [start_time, end_time).
          let base = match first_dep.get(st.trip_id) {
            Some(v) => v
            None => dep
          }
          let rel = dep - base
          for f in freqs {
            // exact_times=0: headway only, no exact departures exist.
            if f.headway_secs <= 0 || f.exact_times != 1 {
              continue
            }
            let mut start = f.start_seconds
            while start < f.end_seconds {
              let when = start + rel + day_shift
              if when >= after_seconds {
                out.push({
                  trip_id: trip.trip_id,
                  route_id: trip.route_id,
                  headsign: trip.trip_headsign,
                  stop_id,
                  departure_seconds: when,
                  service_date,
                })
              }
              start = start + f.headway_secs
            }
          }
        }
        None => {
          let when = dep + day_shift
          if when >= after_seconds {
            out.push({
              trip_id: trip.trip_id,
              route_id: trip.route_id,
              headsign: trip.trip_headsign,
              stop_id,
              departure_seconds: when,
              service_date,
            })
          }
        }
      }
    }
  }
  out.sort_by(fn(a, b) { a.departure_seconds - b.departure_seconds })
  if out.length() > limit {
    out[0:limit].to_owned()
  } else {
    out
  }
}

///|
/// Frequency-based service windows (frequencies.txt exact_times=0)
/// serving `stop_id`, for service days yesterday/today/tomorrow,
/// keeping windows that have not yet ended at `after_seconds`
/// (seconds since the query day's midnight), at most `limit`.
///
/// Each result is a headway window at this stop, not a departure:
/// GTFS does not schedule exact times for exact_times=0, so no
/// individual departure time can be derived. Present as
/// "every headway_secs between window_start and window_end".
pub fn frequency_windows(
  feed : Feed,
  stop_id : String,
  date : Date,
  after_seconds : Int32,
  limit~ : Int32 = 5,
) -> Array[FrequencyWindow] {
  let out : Array[FrequencyWindow] = []
  if limit <= 0 {
    return out
  }
  let trips : Map[String, Trip] = Map([])
  for t in feed.trips {
    trips.set(t.trip_id, t)
  }
  let first_dep : Map[String, Int32] = Map([])
  for st in feed.stop_times {
    let dep = if st.departure_seconds >= 0 {
      st.departure_seconds
    } else {
      st.arrival_seconds
    }
    if dep >= 0 {
      match first_dep.get(st.trip_id) {
        Some(cur) => if dep < cur { first_dep.set(st.trip_id, dep) }
        None => first_dep.set(st.trip_id, dep)
      }
    }
  }
  let freq_by_trip : Map[String, Array[Frequency]] = Map([])
  for f in feed.frequencies {
    if f.exact_times == 0 {
      match freq_by_trip.get(f.trip_id) {
        Some(list) => list.push(f)
        None => freq_by_trip.set(f.trip_id, [f])
      }
    }
  }
  for offset in [-1, 0, 1] {
    let service_date = add_days(date, offset)
    let day_shift = offset * 86400
    for st in feed.stop_times {
      if st.stop_id != stop_id {
        continue
      }
      let dep = if st.departure_seconds >= 0 {
        st.departure_seconds
      } else {
        st.arrival_seconds
      }
      if dep < 0 {
        continue
      }
      guard trips.get(st.trip_id) is Some(trip) else { continue }
      if !service_active(feed, trip.service_id, service_date) {
        continue
      }
      match freq_by_trip.get(st.trip_id) {
        Some(freqs) => {
          let base = match first_dep.get(st.trip_id) {
            Some(v) => v
            None => dep
          }
          let rel = dep - base
          for f in freqs {
            if f.headway_secs <= 0 {
              continue
            }
            let window_start = f.start_seconds + rel + day_shift
            let window_end = f.end_seconds + rel + day_shift
            if window_end > after_seconds {
              out.push({
                trip_id: trip.trip_id,
                route_id: trip.route_id,
                headsign: trip.trip_headsign,
                stop_id,
                window_start_seconds: window_start,
                window_end_seconds: window_end,
                headway_secs: f.headway_secs,
                service_date,
              })
            }
          }
        }
        None => ()
      }
    }
  }
  out.sort_by(fn(a, b) { a.window_start_seconds - b.window_start_seconds })
  if out.length() > limit {
    out[0:limit].to_owned()
  } else {
    out
  }
}

///|
/// One-line feed summary, handy for logs and demo output.
pub fn Feed::summary(self : Feed) -> String {
  "agencies=" +
  self.agencies.length().to_string() +
  " stops=" +
  self.stops.length().to_string() +
  " routes=" +
  self.routes.length().to_string() +
  " trips=" +
  self.trips.length().to_string() +
  " stop_times=" +
  self.stop_times.length().to_string() +
  " services=" +
  self.calendar.length().to_string() +
  " exceptions=" +
  self.calendar_dates.length().to_string() +
  " frequencies=" +
  self.frequencies.length().to_string()
}
